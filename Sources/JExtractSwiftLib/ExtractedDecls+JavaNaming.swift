//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2024-2026 Apple Inc. and the Swift.org project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of Swift.org project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

import SwiftExtract

// ==== -----------------------------------------------------------------------
// MARK: Java name typealiases

package typealias JavaClassName = String
package typealias JavaFullyQualifiedClassName = String
package typealias JavaPackageName = String

extension AnalysisResult {
  func inheritedProtocols(of type: ExtractedNominalType) -> [ExtractedNominalType] {
    type.inheritedTypes.compactMap { inherited in
      if let decl = inherited.asNominalTypeDeclaration,
        decl.kind == .protocol,
        let parent = extractedTypes[decl.qualifiedName],
        parent.identity == decl.identity
      {
        return parent
      }
      return nil
    }
  }
}

extension ExtractedNominalType {
  var protocolInstanceRequirements: [ExtractedFunc] {
    (methods + variables).filter { !$0.isStatic && !$0.isClass }
  }

  /// Structured Java-output-facing type name — "FishBox" for a specialization
  /// registered via `typealias FishBox = Box<Fish>`, the qualified base name
  /// for a non-specialized type. For Java generation that's also the
  /// generated class name.
  package var effectiveJavaTypeName: SwiftQualifiedTypeName { effectiveOutputTypeName }

  /// Fully-qualified Java-output name (string form of `effectiveJavaTypeName`).
  package var effectiveJavaName: String {
    effectiveJavaTypeName.fullName
  }

  /// Simple (unqualified) Java-output class name. Used for file naming
  /// and Java-side declarations.
  package var effectiveJavaSimpleName: String {
    specializedTypeName ?? swiftNominal.name
  }

  package var javaGenericClause: String { outputGenericClause }

  /// The input file whose `+SwiftJava.swift` output holds this type's thunks: the file declaring it or,
  /// for a type another module declares, the first file of `swiftModuleName` that extends it. A build
  /// compiles one output per input file of the module, so an output named after another module's file
  /// would not be built. Known types, like Foundation's, keep their own output, which the build expects too.
  package func thunkSourceFilePath(swiftModuleName: String) -> String {
    guard swiftNominal.moduleName != swiftModuleName, swiftNominal.knownTypeKind == nil else {
      return sourceFilePath
    }
    let members = initializers + methods + variables
    return members.lazy.compactMap(\.sourceFilePath).first ?? sourceFilePath
  }
}

// ==== -----------------------------------------------------------------------
// MARK: Java-facing name aliases for ExtractedFunc

extension ExtractedFunc {
  /// The Java getter name for a Swift property/subscript getter, following
  /// Java Beans conventions: `get<Name>` for non-boolean, `is<Name>` for
  /// boolean (unless the property already starts with `is`, in which case
  /// the original name is preserved).
  ///
  /// Returns `nil` when the underlying declaration is not a getter — i.e. a
  /// regular function, initializer, enum case, or setter — since those don't
  /// have a Java getter name.
  package var javaGetterName: String? {
    switch apiKind {
    case .getter, .subscriptGetter: break
    case .setter, .subscriptSetter, .function, .initializer, .enumCase, .binaryOperator, .prefixOperator, .postfixOperator: return nil
    }

    let returnsBoolean = self.functionSignature.result.type.asNominalTypeDeclaration?.knownTypeKind == .bool
    // A property named with backticks, such as `default`, is `getDefault` in Java.
    let name = self.name.unescapedSwiftName

    if !returnsBoolean {
      return "get\(name.firstCharacterUppercased)"
    } else if !name.hasJavaBooleanNamingConvention {
      return "is\(name.firstCharacterUppercased)"
    } else {
      return name
    }
  }

  /// The Java setter name for a Swift property/subscript setter. If the
  /// property already starts with `is` (boolean naming), the `is` prefix is
  /// stripped so the setter becomes `set<Name>` per Java Beans spec.
  ///
  /// Returns `nil` when the underlying declaration is not a setter — i.e. a
  /// regular function, initializer, enum case, or getter — since those don't
  /// have a Java setter name.
  package var javaSetterName: String? {
    switch apiKind {
    case .setter, .subscriptSetter: break
    case .getter, .subscriptGetter, .function, .initializer, .enumCase, .binaryOperator, .prefixOperator, .postfixOperator: return nil
    }

    let isBooleanSetter = self.functionSignature.parameters.first?.type.asNominalTypeDeclaration?.knownTypeKind == .bool
    let name = self.name.unescapedSwiftName

    if isBooleanSetter && name.hasJavaBooleanNamingConvention {
      // Safe to force unwrap due to `hasJavaBooleanNamingConvention` check.
      let propertyName = name.split(separator: "is", maxSplits: 1).last!
      return "set\(propertyName)"
    } else {
      return "set\(name.firstCharacterUppercased)"
    }
  }
}
