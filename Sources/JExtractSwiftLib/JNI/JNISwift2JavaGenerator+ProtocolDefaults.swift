//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2026 Apple Inc. and the Swift.org project authors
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

extension JNISwift2JavaGenerator {
  struct ProtocolDefaults {
    let methods: OrderedDictionary<ExtractedNominalType, [TranslatedFunctionDecl]>
    let requirements: Set<ExtractedFunc>

    init() {
      methods = [:]
      requirements = []
    }

    init(_ generator: JNISwift2JavaGenerator) {
      let analysis = generator.analysis
      self.methods = generator.interfaceProtocolWrappers.compactMapValues(defaults(for:))
      self.requirements = Set(methods.values.joined().map(\.original))

      func defaults(for receiver: JavaInterfaceSwiftWrapper) -> [TranslatedFunctionDecl]? {
        let type = receiver.importedType

        // Only consider methods because wrappers don't support property requirements yet.
        let requirements = Set(type.protocolExtensionMethods.compactMap(analysis.protocolRequirement(forExtensionMember:)))
        if requirements.isEmpty {
          return nil
        }

        var defaults: [TranslatedFunctionDecl] = []
        for function in receiver.functions {
          let method = function.method
          guard requirements.contains(method) else { continue }
          guard case .instance(.byValue, _) = method.functionSignature.selfParameter else {
            generator.logger.warning("Skipping Java default method for '\(method.displayName)' because only by-value receivers are supported.")
            continue
          }
          guard !method.isAsync, !method.isIsolated else {
            generator.logger.warning("Skipping Java default method for '\(method.displayName)' because it is async.")
            continue
          }
          guard let translated = generator.translatedDecl(for: method) else { continue }

          defaults.append(Self.makeDefaultFunc(translated, receiver: receiver, module: generator.swiftModuleName))
        }
        return defaults.isEmpty ? nil : defaults
      }
    }

    private static func makeDefaultFunc(
      _ translated: TranslatedFunctionDecl,
      receiver: JavaInterfaceSwiftWrapper,
      module: String
    ) -> TranslatedFunctionDecl {
      let box = JNISwift2JavaGenerator.protocolParameterBoxClassName(protocolTypes: [receiver.protocolType])
      let javaObject = "\(receiver.javaInterfaceName)(javaThis: receiver$!, environment: environment)"
      let swiftReceiver = "(\(box)(\(receiver.javaInterfaceVariableName): \(javaObject)) as any \(receiver.wrapperName))"
      let parameter = JavaParameter(name: "receiver$", type: .javaLangObject)

      var target = translated
      target.parentName = SwiftQualifiedTypeName(module)
      target.nativeFunctionName = "$default$\(receiver.importedType.effectiveJavaSimpleName)$\(target.name)"
      target.translatedFunctionSignature.selfParameter = TranslatedParameter(parameter: parameter, conversion: .placeholder)
      target.translatedFunctionSignature.selfTypeParameter = nil
      target.nativeFunctionSignature = NativeFunctionSignature(
        selfParameter: NativeParameter(
          parameters: [parameter],
          conversion: .constant(swiftReceiver),
          indirectConversion: nil,
          conversionCheck: nil
        ),
        selfTypeParameter: nil,
        parameters: target.nativeFunctionSignature.parameters,
        result: target.nativeFunctionSignature.result
      )
      return target
    }
  }
}
