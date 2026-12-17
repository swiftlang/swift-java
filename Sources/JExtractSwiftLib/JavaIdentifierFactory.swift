//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2025 Apple Inc. and the Swift.org project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of Swift.org project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

import OrderedCollections
import SwiftExtract

/// Detects Java method name conflicts caused by Swift overloads that differ
/// only in parameter labels. When a conflict is detected, the affected methods
/// get a camelCase suffix derived from their parameter labels (e.g. `takeValueA`,
/// `takeValueB`) so that Java can distinguish them.
package struct JavaIdentifierFactory {
  private let resolvedNames: [ExtractedFunc: String]

  package init(analysis: AnalysisResult) {
    var names: [ExtractedFunc: String] = [:]
    var requirements: [ExtractedNominalType: [ExtractedFunc]] = [:]

    func resolve(_ type: ExtractedNominalType) -> [ExtractedFunc] {
      if let cached = requirements[type] { return cached }
      requirements[type] = [] // Break cycles in invalid inputs.

      let inherited = OrderedSet(analysis.inheritedProtocols(of: type).flatMap(resolve)).elements
      let methods = type.initializers + type.variables + type.methods
      Self.resolveNames(for: methods, inherited: inherited, into: &names)

      if type.swiftNominal.kind == .protocol {
        let all = methods + inherited
        requirements[type] = all
        return all
      } else {
        return []
      }
    }

    Self.resolveNames(for: analysis.extractedGlobalFuncs + analysis.extractedGlobalVariables, inherited: [], into: &names)
    for type in analysis.extractedTypes.values {
      _ = resolve(type)
    }
    self.resolvedNames = names
  }


  private static func resolveNames(
    for methods: [ExtractedFunc],
    inherited: [ExtractedFunc],
    into names: inout [ExtractedFunc: String]
  ) {
    let requirements = Dictionary(grouping: inherited, by: javaBaseName)
    struct MethodSignature: Hashable {
      var javaName: String
      var parameterTypes: [String]
    }
    var reservedSignatures: Set<MethodSignature> = []
    for requirement in inherited {
      guard let inheritedJavaName = names[requirement] else {
        fatalError("Missing Java name for inherited requirement '\(requirement.swiftDecl.qualifiedNameForDebug)'")
      }
      reservedSignatures.insert(.init(javaName: inheritedJavaName, parameterTypes: parameterTypes(requirement)))
    }

    for (baseName, group) in Dictionary(grouping: methods, by: javaBaseName) {
      // Overloads with different parameter types can keep the same Java name:
      //   func foo(a: Int)     -> foo(long)
      //   func foo(b: String)  -> foo(String)
      //
      // Overloads that differ only in argument labels need disambiguation:
      //   func foo(a: Int)     -> fooA(long)
      //   func foo(b: Int)     -> fooB(long)
      let hasDuplicateSignatures = group.count > 1 && Set(group.map(parameterTypes)).count < group.count
      for method in group {
        if let requirement = requirements[baseName]?.first(where: method.satisfies) {
          names[method] = names[requirement]
          continue
        }

        func conflicts(_ name: String) -> Bool {
          if reservedSignatures.isEmpty {
            return false // Fast path for types without inherited requirements.
          }
          return reservedSignatures.contains(.init(javaName: name, parameterTypes: parameterTypes(method)))
        }

        var name = safeMethodName(baseName)
        if hasDuplicateSignatures || conflicts(name) {
          name = safeMethodName(baseName + paramsSuffix(method))
        }
        // An unlabeled overload may still have the inherited name after suffixing.
        while conflicts(name) {
          name += "_"
        }
        names[method] = name
      }
    }
  }

  private static func parameterTypes(_ method: ExtractedFunc) -> [String] {
    method.functionSignature.parameters.map { $0.type.description }
  }

  package func makeJavaMethodName(_ decl: ExtractedFunc) -> String {
    // Synthetic declarations such as enum getAsCase helpers are created during translation.
    resolvedNames[decl] ?? Self.safeMethodName(Self.javaBaseName(decl))
  }

  private static func safeMethodName(_ name: String) -> String {
    javaKeywords.contains(name) || finalObjectMethods.contains(name) ? name + "_" : name
  }

  private static func javaBaseName(_ decl: ExtractedFunc) -> String {
    switch decl.apiKind {
    case .getter, .subscriptGetter: decl.javaGetterName!
    case .setter, .subscriptSetter: decl.javaSetterName!
    case .function, .initializer, .enumCase: decl.name
    case .binaryOperator, .prefixOperator, .postfixOperator: javaOperatorName(decl.name)
    }
  }

  private static func paramsSuffix(_ decl: ExtractedFunc) -> String {
    switch decl.apiKind {
    case .getter, .subscriptGetter, .setter, .subscriptSetter:
      return ""
    case .prefixOperator, .postfixOperator:
      // A prefix and a postfix form of one operator, like `prefix func ...` and
      // `postfix func ...`, take the same parameter, so only the fixity tells them apart.
      return decl.apiKind == .prefixOperator ? "Prefix" : "Postfix"
    default:
      if decl.functionSignature.parameters.isEmpty {
        // A parameterless function that still conflicts (e.g. with a property
        // getter) gets a bare "_" so it compiles as a distinct Java method.
        return "_"
      }
      let labels = decl.functionSignature.parameters.compactMap(\.argumentLabel)
      // Join labels in camelCase: takeValue(a:) → takeValueA
      return labels.map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
    }
  }

  static func javaOperatorName(_ swiftName: String) -> String {
    var index = swiftName.startIndex
    var javaName = ""

    while index < swiftName.endIndex {
      let isFirstToken = index == swiftName.startIndex
      let oneCharacterEndIndex = swiftName.index(after: index)
      let oneCharacterToken = String(swiftName[index..<oneCharacterEndIndex])
      var tokenEndIndex: String.Index = oneCharacterEndIndex
      var tokenName = knownOperatorNames[oneCharacterToken] ?? "operator"

      // Prefer a known two-character token if it exists, e.g. `==` instead of `=` + `=`.
      if oneCharacterEndIndex < swiftName.endIndex {
        let twoCharacterEndIndex = swiftName.index(after: oneCharacterEndIndex)
        let twoCharacterToken = String(swiftName[index..<twoCharacterEndIndex])
        if let knownName = knownOperatorNames[twoCharacterToken] {
          tokenEndIndex = twoCharacterEndIndex
          tokenName = knownName
        }
      }

      javaName += isFirstToken ? tokenName : tokenName.firstCharacterUppercased
      index = tokenEndIndex
    }

    return javaName
  }

  private static let knownOperatorNames: [String: String] = [
    "+": "plus",
    "-": "minus",
    "*": "times",
    "/": "dividedBy",
    "%": "remainder",
    "<<": "shiftedLeft",
    ">>": "shiftedRight",
    "|": "bitwiseOr",
    "~": "bitwiseNot",
    "==": "isEqual",
    "!=": "isNotEqual",
    "<": "lessThan",
    "<=": "lessThanOrEqual",
    ">": "greaterThan",
    ">=": "greaterThanOrEqual",
    "&": "bitwiseAnd",
    "^": "bitwiseXor",
    "??": "coalescingNil",
    "!": "logicalNot",
    "=": "equal",
    "&&": "and",
    "||": "or",
    ".": "dot",
  ]

  static let javaKeywords: Set<String> = [
    /// https://docs.oracle.com/javase/specs/jls/se25/html/jls-3.html#jls-3.9
    "abstract", "continue", "for", "new", "switch",
    "assert", "default", "if", "package", "synchronized",
    "boolean", "do", "goto", "private", "this",
    "break", "double", "implements", "protected", "throw",
    "byte", "else", "import", "public", "throws",
    "case", "enum", "instanceof", "return", "transient",
    "catch", "extends", "int", "short", "try",
    "char", "final", "interface", "static", "void",
    "class", "finally", "long", "strictfp", "volatile",
    "const", "float", "native", "super", "while",
    "_",

    /// literals
    "true", "false", "null",
  ]

  /// Final methods of `java.lang.Object`, which a generated method can't declare again.
  static let finalObjectMethods: Set<String> = ["getClass", "notify", "notifyAll", "wait"]

  /// Swift keywords that can't name a parameter or a local variable without backticks.
  static let reservedSwiftKeywords: Set<String> = [
    "associatedtype", "class", "deinit", "enum", "extension", "fileprivate", "func", "import", "init", "inout",
    "internal", "let", "operator", "precedencegroup", "private", "protocol", "public", "rethrows", "static",
    "struct", "subscript", "typealias", "var", "break", "case", "catch", "continue", "default", "defer", "do",
    "else", "fallthrough", "for", "guard", "if", "in", "repeat", "return", "switch", "throw", "where", "while",
    "Any", "as", "false", "is", "nil", "self", "Self", "super", "throws", "true", "try",
  ]
}

extension String {
  /// This name, made usable as a parameter or local variable in both the generated Java and Swift: a Java or
  /// Swift keyword such as `long` or `default` gets a `_` suffix.
  package var javaSafeIdentifier: String {
    JavaIdentifierFactory.javaKeywords.contains(self) || JavaIdentifierFactory.reservedSwiftKeywords.contains(self)
      ? self + "_" : self
  }
}
