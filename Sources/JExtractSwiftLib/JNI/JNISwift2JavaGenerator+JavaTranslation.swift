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

import CodePrinting
import SwiftExtract
import SwiftJavaConfigurationShared
import SwiftJavaJNICore
import SwiftSyntax

extension ExtractedFunc {
  /// An async task may outlive the Java arena where it would have to write back a mutation.
  var hasUnsupportedAsyncMutation: Bool {
    guard isAsync || isIsolated || isImplicitlyAsync else { return false }
    if case .instance(.inout, _) = functionSignature.selfParameter { return true }
    if functionSignature.parameters.contains(where: \.isInout) { return true }

    // SwiftExtract currently describes even a mutating getter's self as by-value.
    let block: AccessorBlockSyntax?
    switch apiKind {
    case .getter:
      block = swiftDecl.as(VariableDeclSyntax.self)?.bindings.first { $0.pattern.trimmedDescription == name }?.accessorBlock
    case .subscriptGetter:
      block = swiftDecl.as(SubscriptDeclSyntax.self)?.accessorBlock
    default:
      return false
    }
    guard case .accessors(let accessors) = block?.accessors else { return false }
    return accessors.contains {
      $0.accessorSpecifier.tokenKind == .keyword(.get) && $0.modifier?.name.tokenKind == .keyword(.mutating)
    }
  }
}

extension JNISwift2JavaGenerator {
  enum ArenaParameterName {
    static let caller = "swiftArena"
    static let asyncResult = "resultArena$"
  }

  var javaTranslator: JavaTranslation {
    JavaTranslation(
      config: config,
      swiftModuleName: swiftModuleName,
      javaPackage: self.javaPackage,
      javaClassLookupTable: self.javaClassLookupTable,
      moduleJavaPackages: self.moduleJavaPackages,
      knownTypes: SwiftKnownTypes(symbolTable: lookupContext.symbolTable),
      protocolWrappers: self.interfaceProtocolWrappers,
      logger: self.logger,
      errorTypes: self.swiftErrorTypes,
      javaIdentifiers: self.javaIdentifiers
    )
  }

  func translatedDecl(
    for decl: ExtractedFunc
  ) -> TranslatedFunctionDecl? {
    if let cached = translatedDecls[decl] {
      return cached
    }

    if isActorIsolatedSetter(decl) {
      return nil
    }

    var translated: TranslatedFunctionDecl?
    do {
      translated = try self.javaTranslator.translate(decl)
    } catch JavaTranslationError.unsupportedAsyncMutation {
      if skippedAsyncDecls.insert(decl).inserted {
        self.logger.warning("Skipping '\(decl.swiftDecl.qualifiedNameForDebug)': an async task cannot write back to a closed Swift arena.")
      }
      return nil
    } catch JavaTranslationError.unsupportedAsyncBuffer {
      if skippedAsyncDecls.insert(decl).inserted {
        self.logger.warning("Skipping '\(decl.swiftDecl.qualifiedNameForDebug)': a borrowed JNI buffer cannot outlive the call.")
      }
      return nil
    } catch {
      self.logger.debug("Failed to translate: '\(decl.swiftDecl.qualifiedNameForDebug)'; \(error)")
      translated = nil
    }

    if let candidate = translated, collidesWithThrowableMember(candidate, of: decl) {
      translated = nil
    }

    translatedDecls[decl] = translated
    return translated
  }

  /// Whether `decl` is a setter that can only run on an actor's executor, in which case it is skipped with a warning.
  ///
  /// Swift does not allow mutating actor-isolated state from outside the actor, not even with `await`,
  /// and there are no async setters, so no thunk can be generated for it. The getter is still exported (as an async accessor).
  private func isActorIsolatedSetter(_ decl: ExtractedFunc) -> Bool {
    guard decl.apiKind == .setter || decl.apiKind == .subscriptSetter,
      decl.functionSignature.isAsync || decl.functionSignature.isIsolated
        || decl.functionSignature.isImplicitlyAsync
    else {
      return false
    }

    if skippedAsyncDecls.insert(decl).inserted {
      self.logger.warning(
        "Skipping setter for '\(decl.swiftDecl.qualifiedNameForDebug)': actor-isolated state cannot be mutated from outside the actor. Expose an isolated method that performs the mutation instead."
      )
    }
    return true
  }

  /// Zero-argument `Throwable` members that a generated `SwiftError` subclass cannot redeclare with another meaning.
  static let throwableMemberNames: Set<String> = [
    "getMessage", "getLocalizedMessage", "getCause", "fillInStackTrace", "printStackTrace", "getStackTrace",
    "getSuppressed",
  ]

  /// Whether `translated`, a member of an error type, would clash with a `java.lang.Throwable` method
  /// on the generated exception class, in which case it is skipped with a warning.
  private func collidesWithThrowableMember(_ translated: TranslatedFunctionDecl, of decl: ExtractedFunc) -> Bool {
    guard let parent = decl.parentType?.asNominalTypeDeclaration,
      self.swiftErrorTypes.contains(parent.identity),
      translated.translatedFunctionSignature.parameters.isEmpty,
      Self.throwableMemberNames.contains(translated.name)
    else {
      return false
    }

    // `getMessage()`/`getLocalizedMessage()` returning a String naturally override the Throwable ones.
    let isStringOverride =
      ["getMessage", "getLocalizedMessage"].contains(translated.name)
      && translated.translatedFunctionSignature.result.javaType == .javaLangString
    if isStringOverride {
      return false
    }

    self.logger.warning(
      "Skipping '\(parent.qualifiedName).\(translated.name)': it collides with 'java.lang.Throwable.\(translated.name)()' on the generated exception class."
    )
    return true
  }

  func translatedEnumCase(
    for decl: ExtractedEnumCase
  ) -> TranslatedEnumCase? {
    if let cached = translatedEnumCases[decl] {
      return cached
    }

    let translated: TranslatedEnumCase?
    do {
      let translation = JavaTranslation(
        config: config,
        swiftModuleName: swiftModuleName,
        javaPackage: self.javaPackage,
        javaClassLookupTable: self.javaClassLookupTable,
        moduleJavaPackages: self.moduleJavaPackages,
        knownTypes: SwiftKnownTypes(symbolTable: lookupContext.symbolTable),
        protocolWrappers: self.interfaceProtocolWrappers,
        logger: self.logger,
        errorTypes: self.swiftErrorTypes,
        javaIdentifiers: self.javaIdentifiers,
      )
      translated = try translation.translate(enumCase: decl)
    } catch {
      self.logger.debug("Failed to translate: '\(decl.swiftDecl.qualifiedNameForDebug)'; \(error)")
      translated = nil
    }

    translatedEnumCases[decl] = translated
    return translated
  }

  struct JavaTranslation {
    let config: Configuration
    let swiftModuleName: String
    let javaPackage: String
    let javaClassLookupTable: JavaClassLookupTable
    let moduleJavaPackages: ModuleJavaPackages
    var knownTypes: SwiftKnownTypes
    let protocolWrappers: [ExtractedNominalType: JavaInterfaceSwiftWrapper]
    let logger: Logger
    /// Module-qualified identities of extracted types that are surfaced to Java as `SwiftError` exceptions.
    let errorTypes: Set<SwiftNominalIdentity>
    let javaIdentifiers: JavaIdentifierFactory
    var isAsyncCall = false
    var resultArenaName: String {
      isAsyncCall && config.effectiveAsyncFuncMode == .completableFuture ? ArenaParameterName.asyncResult : ArenaParameterName.caller
    }

    func translate(enumCase: ExtractedEnumCase) throws -> TranslatedEnumCase {
      let methodName = "" // TODO: Used for closures, replace with better name?

      let parameterResults = try enumCase.parameters.enumerated().map { idx, parameter in
        let resultName = (parameter.name ?? "arg\(idx)").javaSafeIdentifier
        let translatedResult = try self.translateResult(
          swiftType: parameter.type,
          methodName: methodName,
          resultName: resultName
        )
        return (
          parameter: JavaParameter(name: resultName, type: translatedResult.javaType),
          requiresSwiftArena: translatedResult.conversion.requiresSwiftArena
        )
      }

      let associatedValueTypes = enumCase.parameters.map { param in
        param.type.description
      }.joined(separator: .comma)
      let javaCaseClassName = enumCase.name.firstCharacterUppercased
      let resultType = knownTypes.optionalSugar(
        .tuple(
          enumCase.parameters.map {
            SwiftTupleElement(label: nil, type: $0.type)
          }
        )
      )
      let getAsCaseFunction: ExtractedFunc? =
        if !enumCase.parameters.isEmpty {
          ExtractedFunc(
            module: enumCase.enumType.nominalTypeDecl.moduleName,
            swiftDecl: DeclSyntax("func getAs\(raw: javaCaseClassName)() -> (\(raw: associatedValueTypes))?"),
            name: "getAs\(javaCaseClassName)",
            apiKind: .function,
            functionSignature: .init(
              selfParameter: .instance(convention: .byValue, swiftType: .nominal(enumCase.enumType)),
              parameters: [],
              result: .init(convention: .direct, type: resultType),
              effectSpecifiers: [],
              genericParameters: [],
              genericRequirements: []
            )
          )
        } else {
          nil
        }

      return TranslatedEnumCase(
        name: javaCaseClassName,
        original: enumCase,
        parameters: parameterResults.map(\.parameter),
        getAsCaseFunction: getAsCaseFunction,
        requiresSwiftArena: parameterResults.contains(where: \.requiresSwiftArena)
      )
    }

    func translate(_ decl: ExtractedFunc) throws -> TranslatedFunctionDecl {
      if decl.hasUnsupportedAsyncMutation {
        throw JavaTranslationError.unsupportedAsyncMutation
      }

      let nativeTranslation = NativeJavaTranslation(
        config: self.config,
        javaPackage: self.javaPackage,
        javaClassLookupTable: self.javaClassLookupTable,
        knownTypes: self.knownTypes,
        protocolWrappers: self.protocolWrappers,
        logger: self.logger,
      )

      // Types with no parent will be outputted inside a "module" class.
      let parentName =
        if let parent = decl.parentType?.asNominalTypeDeclaration {
          parent.qualifiedTypeName
        } else {
          SwiftQualifiedTypeName(swiftModuleName)
        }

      // Name.
      let javaName = javaIdentifiers.makeJavaMethodName(decl)

      // Swift -> Java
      let isAsync = decl.isAsync || decl.isIsolated || decl.isImplicitlyAsync
      var signatureTranslation = self
      signatureTranslation.isAsyncCall = isAsync
      var translatedFunctionSignature = try signatureTranslation.translate(
        functionSignature: decl.functionSignature,
        methodName: javaName,
        parentName: parentName,
      )
      // Java -> Java (native)
      var nativeFunctionSignature = try nativeTranslation.translate(
        functionSignature: decl.functionSignature,
        translatedFunctionSignature: translatedFunctionSignature,
        methodName: javaName,
        parentName: parentName,
      )

      // Closures.
      var funcTypes: [TranslatedFunctionType] = []
      for (idx, param) in decl.functionSignature.parameters.enumerated() {
        let parameterName = (param.parameterName ?? "_\(idx)").javaSafeIdentifier

        switch param.type {
        case .function(let funcTy):
          var translatedClosure = try translateFunctionType(
            name: parameterName,
            swiftType: funcTy,
            parentName: parentName,
          )
          // Lift the escaping-closure spec off the matching `NativeParameter`
          // onto the `TranslatedFunctionType`. This keeps the wrap-java
          // emission colocated with the decl it belongs to, so the thunk
          // printer can emit the `@JavaInterface` Swift struct alongside
          // the cdecl thunk that references it - no generator-level
          // sink/dict/pre-pass required. `NativeParameter` runs 1:1 with
          // the Swift parameters here (a Swift param can lower to multiple
          // *JavaParameter*s but stays one `NativeParameter`), so indexing
          // by `idx` is correct.
          if idx < nativeFunctionSignature.parameters.count {
            translatedClosure.syntheticClosureType =
              nativeFunctionSignature.parameters[idx].syntheticClosure
          }
          funcTypes.append(translatedClosure)
        default:
          break
        }
      }

      // Handle async methods and isolated methods
      if isAsync {
        if nativeFunctionSignature.parameters.contains(where: { $0.conversion.borrowsBuffer }) {
          throw JavaTranslationError.unsupportedAsyncBuffer
        }
        self.convertToAsync(
          translatedFunctionSignature: &translatedFunctionSignature,
          nativeFunctionSignature: &nativeFunctionSignature,
          originalFunctionSignature: decl.functionSignature,
          mode: config.effectiveAsyncFuncMode,
        )
      }

      var thrownJavaType: JavaType?
      if case .nominal(let thrown) = decl.functionSignature.thrownTypedError,
        self.errorTypes.contains(thrown.nominalTypeDecl.identity)
      {
        // Only qualify the package when the error type lives in another Java package
        let thrownPackage = moduleJavaPackages[thrown.nominalTypeDecl.moduleName]
        thrownJavaType = .class(
          package: thrownPackage == self.javaPackage ? nil : thrownPackage,
          name: thrown.nominalTypeDecl.qualifiedName
        )
      }

      return TranslatedFunctionDecl(
        name: javaName,
        isStatic: decl.isStatic || decl.isClass || !decl.hasParent || decl.isInitializer,
        isThrowing: decl.isThrowing,
        thrownJavaType: thrownJavaType,
        isAsync: decl.isAsync,
        isIsolated: decl.isIsolated,
        isImplicitlyAsync: decl.functionSignature.isImplicitlyAsync,
        nativeFunctionName: "$\(javaName)",
        parentName: parentName,
        functionTypes: funcTypes,
        translatedFunctionSignature: translatedFunctionSignature,
        nativeFunctionSignature: nativeFunctionSignature,
      )
    }

    /// Translate Swift closure type to Java functional interface.
    func translateFunctionType(
      name: String,
      swiftType: SwiftFunctionType,
      parentName: SwiftQualifiedTypeName,
    ) throws -> TranslatedFunctionType {
      var translatedParams: [TranslatedParameter] = []

      for (i, param) in swiftType.parameters.enumerated() {
        let paramName = (param.parameterName ?? "_\(i)").javaSafeIdentifier
        translatedParams.append(
          try translateParameter(
            swiftType: param.type,
            parameterName: paramName,
            methodName: name,
            parentName: parentName,
            genericParameters: [],
            genericRequirements: [],
            parameterPosition: nil,
          )
        )
      }

      let translatedResult = try translateResult(swiftType: swiftType.resultType, methodName: name)

      return TranslatedFunctionType(
        name: name,
        parameters: translatedParams,
        result: translatedResult,
        swiftType: swiftType,
      )
    }

    func translate(
      functionSignature: SwiftFunctionSignature,
      methodName: String,
      parentName: SwiftQualifiedTypeName,
    ) throws -> TranslatedFunctionSignature {
      let parameters = try translateParameters(
        functionSignature.parameters.map { ($0.parameterName, $0.type) },
        methodName: methodName,
        parentName: parentName,
        genericParameters: functionSignature.genericParameters,
        genericRequirements: functionSignature.genericRequirements,
      )

      // 'self'
      let selfParameter = try self.translateSelfParameter(
        functionSignature.selfParameter,
        methodName: methodName,
        parentName: parentName,
        genericParameters: functionSignature.genericParameters,
        genericRequirements: functionSignature.genericRequirements,
      )

      let selfTypeParameter = try self.translateSelfTypeParameter(
        functionSignature.selfParameter,
        methodName: methodName,
        parentName: parentName,
        genericParameters: functionSignature.genericParameters,
        genericRequirements: functionSignature.genericRequirements,
      )

      var exceptions: [JavaExceptionType] = []

      if functionSignature.parameters.contains(where: \.type.isArchDependingInteger) {
        exceptions.append(.integerOverflow)
      }

      let resultType = try translateResult(
        swiftType: functionSignature.result.type,
        methodName: methodName,
        genericParameters: functionSignature.genericParameters,
        genericRequirements: functionSignature.genericRequirements,
      )

      return TranslatedFunctionSignature(
        selfParameter: selfParameter,
        selfTypeParameter: selfTypeParameter,
        parameters: parameters,
        result: resultType,
        requiresSwiftArena: resultType.conversion.requiresSwiftArena,
        exceptions: exceptions,
      )
    }

    func translateParameters(
      _ parameters: [(name: String?, type: SwiftType)],
      methodName: String,
      parentName: SwiftQualifiedTypeName,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
    ) throws -> [TranslatedParameter] {
      try parameters.enumerated().map { idx, param in
        let parameterName = (param.name ?? "arg\(idx)").javaSafeIdentifier
        return try translateParameter(
          swiftType: param.type,
          parameterName: parameterName,
          methodName: methodName,
          parentName: parentName,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
          parameterPosition: idx,
        )
      }
    }

    func translateSelfParameter(
      _ selfParameter: SwiftSelfParameter?,
      methodName: String,
      parentName: SwiftQualifiedTypeName,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
    ) throws -> TranslatedParameter? {
      // 'self'
      if case .instance(_, let swiftType) = selfParameter {
        return try self.translateParameter(
          swiftType: swiftType,
          parameterName: "selfPointer",
          methodName: methodName,
          parentName: parentName,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
          parameterPosition: nil,
        )
      } else {
        return nil
      }
    }

    func translateSelfTypeParameter(
      _ selfParameter: SwiftSelfParameter?,
      methodName: String,
      parentName: SwiftQualifiedTypeName,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
    ) throws -> TranslatedParameter? {
      guard let selfParameter else {
        return nil
      }
      let isGeneric = selfParameter.selfType.asNominalTypeDeclaration?.isGeneric == true
      let isProtocol = selfParameter.selfType.asNominalType?.isProtocol == true

      guard isGeneric || isProtocol else {
        return nil
      }

      switch selfParameter {
      case .instance:
        return TranslatedParameter(
          parameter: JavaParameter(name: "selfTypePointer", type: .long),
          conversion: .typeMetadataAddress(.placeholder),
        )
      case .staticMethod, .classMethod, .initializer:
        return TranslatedParameter(
          parameter: JavaParameter(name: "selfTypePointer", type: .long),
          conversion: .constant("$typeMetadataAddressDowncall()"),
        )
      }
    }

    func translateParameter(
      swiftType: SwiftType,
      parameterName: String,
      methodName: String,
      parentName: SwiftQualifiedTypeName,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
      parameterPosition: Int?,
    ) throws -> TranslatedParameter {

      // If the result type should cause any annotations on the method, include them here.
      let parameterAnnotations: [JavaAnnotation] = getJavaTypeAnnotations(swiftType: swiftType, config: config)

      switch swiftType {
      case .nominal(let nominalType):
        let nominalTypeName = nominalType.nominalTypeDecl.qualifiedName

        if let knownType = nominalType.asKnownType {
          switch knownType {
          case .optional(let wrapped):
            return try translateOptionalParameter(
              wrappedType: wrapped,
              parameterName: parameterName,
              genericParameters: genericParameters,
              genericRequirements: genericRequirements,
            )

          case .array(let elementType):
            return try translateArrayParameter(
              elementType: elementType,
              parameterName: parameterName,
              genericParameters: genericParameters,
              genericRequirements: genericRequirements,
            )

          case .dictionary(let keyType, let valueType):
            return try translateDictionaryParameter(
              keyType: keyType,
              valueType: valueType,
              parameterName: parameterName,
              genericParameters: genericParameters,
              genericRequirements: genericRequirements,
            )

          case .set(let elementType):
            return try translateSetParameter(
              elementType: elementType,
              parameterName: parameterName,
              genericParameters: genericParameters,
              genericRequirements: genericRequirements,
            )

          case .foundationDate, .essentialsDate, .foundationData, .essentialsData, .foundationURL, .essentialsURL:
            break // Handled as wrapped struct

          case .unsafeRawBufferPointer, .unsafeMutableRawBufferPointer:
            return TranslatedParameter(
              parameter: JavaParameter(name: parameterName, type: .array(.byte)),
              conversion: .placeholder
            )

          case .foundationUUID, .essentialsUUID:
            return TranslatedParameter(
              parameter: JavaParameter(name: parameterName, type: .javaUtilUUID),
              conversion: .method(.placeholder, function: "toString"),
            )

          default:
            guard let javaType = JNIJavaTypeTranslator.translate(knownType: knownType.kind, config: self.config) else {
              throw JavaTranslationError.unsupportedSwiftType(swiftType)
            }

            return TranslatedParameter(
              parameter: JavaParameter(name: parameterName, type: javaType, annotations: parameterAnnotations),
              conversion: .placeholder,
            )
          }
        }

        if nominalType.isSwiftJavaWrapper {
          guard let javaType = nominalTypeName.parseJavaClassFromSwiftJavaName(in: self.javaClassLookupTable) else {
            throw JavaTranslationError.wrappedJavaClassTranslationNotProvided(swiftType)
          }

          return TranslatedParameter(
            parameter: JavaParameter(name: parameterName, type: javaType, annotations: parameterAnnotations),
            conversion: .placeholder,
          )
        }

        let javaType = JavaType.class(
          package: moduleJavaPackages[nominalType.nominalTypeDecl.moduleName],
          name: nominalTypeName,
          typeParameters: try nominalType.genericArguments.map { swiftType in
            try translateGenericTypeParameter(
              swiftType,
              genericParameters: genericParameters,
              genericRequirements: genericRequirements,
            )
          },
        )

        // We assume this is a JExtract class.
        return TranslatedParameter(
          parameter: JavaParameter(
            name: parameterName,
            type: .concrete(javaType),
            annotations: parameterAnnotations,
          ),
          conversion: .valueMemoryAddress(.placeholder),
        )

      case .tuple([]):
        return TranslatedParameter(
          parameter: JavaParameter(name: parameterName, type: .void, annotations: parameterAnnotations),
          conversion: .placeholder,
        )

      case .function(let functionType):
        return translateFunctionParameter(
          swiftType: swiftType,
          functionType: functionType,
          parameterName: parameterName,
          methodName: methodName,
          parentName: parentName,
          parameterAnnotations: parameterAnnotations
        )

      case .opaque(let proto), .existential(let proto):
        guard let parameterPosition else {
          fatalError("Cannot extract opaque or existential type that is not a parameter: \(proto)")
        }

        return try translateProtocolParameter(
          protocolType: proto,
          parameterName: parameterName,
          javaGenericName: "_T\(parameterPosition)",
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
        )

      case .genericParameter(let generic):
        if let concreteTy = swiftType.typeIn(
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
        ) {
          return try translateProtocolParameter(
            protocolType: concreteTy,
            parameterName: parameterName,
            javaGenericName: generic.name,
            genericParameters: genericParameters,
            genericRequirements: genericRequirements,
          )
        }

        throw JavaTranslationError.unsupportedSwiftType(swiftType)

      case .metatype:
        return TranslatedParameter(
          parameter: JavaParameter(name: parameterName, type: .long),
          conversion: .typeMetadataAddress(.placeholder),
        )

      case .tuple(let elements) where elements.count == 1:
        return try translateParameter(
          swiftType: elements[0].type,
          parameterName: parameterName,
          methodName: methodName,
          parentName: parentName,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
          parameterPosition: parameterPosition,
        )

      case .tuple(let elements) where !elements.isEmpty:
        return try translateTupleParameter(
          elements: elements,
          parameterName: parameterName,
          methodName: methodName,
          parentName: parentName,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
          parameterPosition: parameterPosition,
        )

      case .tuple:
        throw JavaTranslationError.emptyTuple()
      case .composite, .inlineArray:
        throw JavaTranslationError.unsupportedSwiftType(swiftType)
      }
    }

    func translateTupleParameter(
      elements: [SwiftTupleElement],
      parameterName: String,
      methodName: String,
      parentName: SwiftQualifiedTypeName,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
      parameterPosition: Int?,
    ) throws -> TranslatedParameter {
      var elementJavaTypes: [JavaType] = []

      // Generate a conversion that extracts each element from the Tuple
      var elementConversions: [JavaNativeConversionStep] = []
      for (idx, element) in elements.enumerated() {
        let elementTranslated = try translateParameter(
          swiftType: element.type,
          parameterName: "\(parameterName)_\(idx)",
          methodName: methodName,
          parentName: parentName,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
          parameterPosition: parameterPosition,
        )

        // Extract the element from the tuple using .$N field access
        let extraction = JavaNativeConversionStep.replacingPlaceholder(
          elementTranslated.conversion,
          placeholder: "\(parameterName).$\(idx)",
        )
        elementConversions.append(extraction)
        elementJavaTypes.append(elementTranslated.parameter.type.javaType)
      }

      let javaType: JavaType = .tuple(elementTypes: elementJavaTypes)

      return TranslatedParameter(
        parameter: JavaParameter(
          name: parameterName,
          type: javaType,
        ),
        conversion: .commaSeparated(elementConversions),
      )
    }

    func convertToAsync(
      translatedFunctionSignature: inout TranslatedFunctionSignature,
      nativeFunctionSignature: inout NativeFunctionSignature,
      originalFunctionSignature: SwiftFunctionSignature,
      mode: JExtractAsyncFuncMode,
    ) {
      let result = translatedFunctionSignature.result
      let nativeResultType = nativeFunctionSignature.result.javaType
      let receiver: OutParameter
      let translatedFutureType: JavaType
      let conversion: JavaNativeConversionStep

      switch mode {
      case .completableFuture:
        translatedFutureType = .completableFuture(result.javaType)
        receiver = .init(
          name: "resultSink$",
          type: .SwiftAsyncResultSink(nativeResultType, result.javaType),
          allocation: .asyncResultSink(result.conversion)
        )
        conversion = .method(.constant(receiver.name), function: "future")

      case .legacyFuture:
        translatedFutureType = .future(result.javaType)
        receiver = .init(name: "future$", type: .simpleCompletableFuture(nativeResultType), allocation: .new)
        conversion = .method(
          .constant(receiver.name),
          function: "thenApply",
          arguments: [
            .lambda(
              args: ["futureResult$"],
              body: .replacingPlaceholder(result.conversion, placeholder: "futureResult$")
            )
          ]
        )
      }

      translatedFunctionSignature.result = TranslatedResult(
        javaType: translatedFutureType,
        nativeJavaType: .void,
        annotations: result.annotations,
        outParameters: result.outParameters + [receiver],
        conversion: conversion
      )

      nativeFunctionSignature.asyncArguments = zip(translatedFunctionSignature.parameters, originalFunctionSignature.parameters).map {
        AsyncArgument(name: $0.asyncValueName, type: $1.type)
      }
      nativeFunctionSignature.result.conversion = .asyncCompleteFuture(
        swiftFunctionResultType: originalFunctionSignature.result.type,
        nativeFunctionSignature: nativeFunctionSignature,
        isThrowing: originalFunctionSignature.isThrowing || originalFunctionSignature.isImplicitlyThrowing,
        mode: mode
      )
      nativeFunctionSignature.result.javaType = .void
      nativeFunctionSignature.result.outParameters.append(
        .init(name: mode == .completableFuture ? "result_sink" : "result_future", type: receiver.type)
      )
    }

    func translateFunctionParameter(
      swiftType: SwiftType,
      functionType: SwiftFunctionType,
      parameterName: String,
      methodName: String,
      parentName: SwiftQualifiedTypeName,
      parameterAnnotations: [JavaAnnotation]
    ) -> TranslatedParameter {
      // Known `java.util.function` interfaces can't throw checked exceptions,
      // so throwing closures always get a generated interface.
      let interfacejavaType =
        if !functionType.isThrowing, let known = KnownJavaFunctionalInterface.find(functionType) {
          known.javaType
        } else {
          JavaType.class(
            package: javaPackage,
            name: String.javaQualifiedName(parentName.fullName, methodName, parameterName)
          )
        }

      return TranslatedParameter(
        parameter: JavaParameter(
          name: parameterName,
          type: interfacejavaType,
          annotations: parameterAnnotations,
        ),
        conversion: isAsyncCall ? .requireNonNull(.placeholder, message: "\(parameterName) must not be null") : .placeholder,
      )
    }

    func translateProtocolParameter(
      protocolType: SwiftType,
      parameterName: String,
      javaGenericName: String,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
    ) throws -> TranslatedParameter {
      switch protocolType {
      case .nominal:
        return try translateProtocolParameter(
          protocolTypes: [protocolType],
          parameterName: parameterName,
          javaGenericName: javaGenericName,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
        )

      case .composite(let types):
        return try translateProtocolParameter(
          protocolTypes: types,
          parameterName: parameterName,
          javaGenericName: javaGenericName,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
        )

      default:
        throw JavaTranslationError.unsupportedSwiftType(protocolType)
      }
    }

    private func translateProtocolParameter(
      protocolTypes: [SwiftType],
      parameterName: String,
      javaGenericName: String,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
    ) throws -> TranslatedParameter {
      let javaProtocolTypes = try protocolTypes.map {
        try translateGenericTypeParameter(
          $0,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
        )
      }

      // We just pass down the jobject
      return TranslatedParameter(
        parameter: JavaParameter(
          name: parameterName,
          type: .generic(name: javaGenericName, extends: javaProtocolTypes),
          annotations: [],
        ),
        conversion: .placeholder,
      )
    }

    func translateOptionalParameter(
      wrappedType swiftType: SwiftType,
      parameterName: String,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
    ) throws -> TranslatedParameter {
      let parameterAnnotations: [JavaAnnotation] = getJavaTypeAnnotations(swiftType: swiftType, config: config)

      switch swiftType {
      case .nominal(let nominalType):
        let nominalTypeName = nominalType.nominalTypeDecl.qualifiedName

        if let knownType = nominalType.nominalTypeDecl.knownTypeKind {
          switch knownType {
          case .foundationDate, .essentialsDate:
            // Handled as wrapped struct
            break

          case .foundationData, .essentialsData:
            // Handled as wrapped struct
            break

          case .array:
            // Arrays of imported classes and nested arrays aren't supported yet.
            guard case .array(let elementType) = nominalType.asKnownType,
              case .nominal(let elementNominalType) = elementType,
              let elementKnownType = elementNominalType.nominalTypeDecl.knownTypeKind,
              elementKnownType != .array
            else {
              throw JavaTranslationError.unsupportedSwiftType(swiftType)
            }

            let arrayParameter = try translateArrayParameter(
              elementType: elementType,
              parameterName: parameterName,
              genericParameters: genericParameters,
              genericRequirements: genericRequirements
            )
            return TranslatedParameter(
              parameter: JavaParameter(
                name: parameterName,
                type: .optional(arrayParameter.parameter.type.javaType),
                annotations: parameterAnnotations,
              ),
              conversion: .commaSeparated([
                .isOptionalPresent,
                .method(.placeholder, function: "orElse", arguments: [.constant("null")]),
              ]),
            )

          default:
            guard let javaType = JNIJavaTypeTranslator.translate(knownType: knownType, config: self.config) else {
              throw JavaTranslationError.unsupportedSwiftType(swiftType)
            }

            guard let translatedClass = javaType.optionalType, let placeholderValue = javaType.optionalPlaceholderValue
            else {
              throw JavaTranslationError.unsupportedSwiftType(swiftType)
            }

            return TranslatedParameter(
              parameter: JavaParameter(
                name: parameterName,
                type: JavaType(className: translatedClass),
                annotations: parameterAnnotations,
              ),
              conversion: .commaSeparated([
                .isOptionalPresent,
                .method(.placeholder, function: "orElse", arguments: [.constant(placeholderValue)]),
              ]),
            )
          }
        }

        if nominalType.isSwiftJavaWrapper {
          guard let javaType = nominalTypeName.parseJavaClassFromSwiftJavaName(in: self.javaClassLookupTable) else {
            throw JavaTranslationError.wrappedJavaClassTranslationNotProvided(swiftType)
          }

          return TranslatedParameter(
            parameter: JavaParameter(
              name: parameterName,
              type: .optional(javaType),
              annotations: parameterAnnotations,
            ),
            conversion: .method(
              .placeholder,
              function: "orElse",
              arguments: [.constant("null")],
            ),
          )
        }

        // Assume JExtract imported class
        let javaType = try translateGenericTypeParameter(
          swiftType,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
        )
        return TranslatedParameter(
          parameter: JavaParameter(
            name: parameterName,
            type: .optional(javaType),
            annotations: parameterAnnotations,
          ),
          conversion: .method(
            .method(.placeholder, function: "map", arguments: [.constant("\(javaType)::$memoryAddress")]),
            function: "orElse",
            arguments: [.constant("0L")],
          ),
        )
      default:
        throw JavaTranslationError.unsupportedSwiftType(swiftType)
      }
    }

    func translateResult(
      swiftType: SwiftType,
      methodName: String,
      resultName: String = "result",
      genericParameters: [SwiftGenericParameterDeclaration] = [],
      genericRequirements: [SwiftGenericRequirement] = [],
    ) throws -> TranslatedResult {
      // If the result type should cause any annotations on the method, include them here.
      let resultAnnotations: [JavaAnnotation] = getJavaTypeAnnotations(swiftType: swiftType, config: config)

      switch swiftType {
      case .nominal(let nominalType):
        let nominalTypeName = nominalType.nominalTypeDecl.qualifiedName
        if let knownType = nominalType.asKnownType {
          switch knownType {
          case .optional(let wrapped):
            return try translateOptionalResult(
              wrappedType: wrapped,
              methodName: methodName,
              resultName: resultName,
              genericParameters: genericParameters,
              genericRequirements: genericRequirements,
            )

          case .array(let element):
            return try translateArrayResult(
              elementType: element,
              genericParameters: genericParameters,
              genericRequirements: genericRequirements,
            )

          case .dictionary(let key, let value):
            return try translateDictionaryResult(
              keyType: key,
              valueType: value,
              genericParameters: genericParameters,
              genericRequirements: genericRequirements,
            )

          case .set(let element):
            return try translateSetResult(
              elementType: element,
              genericParameters: genericParameters,
              genericRequirements: genericRequirements,
            )

          case .foundationDate, .essentialsDate, .foundationData, .essentialsData, .foundationURL, .essentialsURL:
            // Handled as wrapped struct
            break

          case .foundationUUID, .essentialsUUID:
            return TranslatedResult(
              javaType: .javaUtilUUID,
              nativeJavaType: .javaLangString,
              outParameters: [],
              conversion: .method(
                .constant("java.util.UUID"),
                function: "fromString",
                arguments: [.placeholder],
              ),
            )

          default:
            guard let javaType = JNIJavaTypeTranslator.translate(knownType: knownType.kind, config: self.config) else {
              throw JavaTranslationError.unsupportedSwiftType(swiftType)
            }

            return TranslatedResult(
              javaType: javaType,
              nativeJavaType: javaType,
              annotations: resultAnnotations,
              outParameters: [],
              conversion: .placeholder,
            )
          }
        }

        if nominalType.isSwiftJavaWrapper {
          guard let javaType = nominalTypeName.parseJavaClassFromSwiftJavaName(in: self.javaClassLookupTable) else {
            throw JavaTranslationError.wrappedJavaClassTranslationNotProvided(swiftType)
          }
          return TranslatedResult(
            javaType: javaType,
            nativeJavaType: javaType,
            annotations: resultAnnotations,
            outParameters: [],
            conversion: .placeholder
          )
        }

        let javaType = JavaType.class(
          package: moduleJavaPackages[nominalType.nominalTypeDecl.moduleName],
          name: nominalType.nominalTypeDecl.qualifiedName,
          typeParameters: try nominalType.genericArguments.map { swiftType in
            try translateGenericTypeParameter(
              swiftType,
              genericParameters: genericParameters,
              genericRequirements: genericRequirements,
            )
          },
        )

        // We assume this is a JExtract class.
        if nominalType.nominalTypeDecl.isGeneric {
          return TranslatedResult(
            javaType: javaType,
            nativeJavaType: .void,
            annotations: resultAnnotations,
            outParameters: [.init(name: resultName, type: ._OutSwiftGenericInstance, allocation: .new)],
            conversion: .wrapMemoryAddressUnsafe(
              .commaSeparated([
                .member(.constant(resultName), field: "selfPointer"),
                .member(.constant(resultName), field: "selfTypePointer"),
              ]),
              javaType,
              arena: resultArenaName
            )
          )
        } else {
          return TranslatedResult(
            javaType: javaType,
            nativeJavaType: .long,
            annotations: resultAnnotations,
            outParameters: [],
            conversion: .wrapMemoryAddressUnsafe(.placeholder, javaType, arena: resultArenaName),
          )
        }

      case .tuple([]):
        return TranslatedResult(javaType: .void, nativeJavaType: .void, outParameters: [], conversion: .placeholder)

      case .tuple(let elements) where elements.count == 1:
        return try translateResult(
          swiftType: elements[0].type,
          methodName: methodName,
          resultName: resultName,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
        )

      case .tuple(let elements) where !elements.isEmpty:
        return try translateTupleResult(
          methodName: methodName,
          elements: elements,
          resultName: resultName,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
        )

      case .opaque(let proto), .existential(let proto):
        guard case .nominal(let protoNominalType) = proto, protoNominalType.isProtocol else {
          throw JavaTranslationError.cannotReturnNonExtractedProtocol(proto)
        }

        let interfaceJavaType = JavaType.class(
          package: moduleJavaPackages[protoNominalType.nominalTypeDecl.moduleName],
          name: protoNominalType.nominalTypeDecl.qualifiedName,
        )
        let boxJavaType = JavaType.class(
          package: moduleJavaPackages[protoNominalType.nominalTypeDecl.moduleName],
          name: protoNominalType.nominalTypeDecl.javaExistentialBoxName,
        )

        return TranslatedResult(
          javaType: interfaceJavaType,
          nativeJavaType: .void,
          annotations: resultAnnotations,
          outParameters: [.init(name: resultName, type: ._OutSwiftGenericInstance, allocation: .new)],
          conversion: .wrapMemoryAddressUnsafe(
            .commaSeparated([
              .member(.constant(resultName), field: "selfPointer"),
              .member(.constant(resultName), field: "selfTypePointer"),
            ]),
            boxJavaType,
            arena: resultArenaName
          )
        )

      case .metatype, .tuple, .function, .genericParameter, .composite, .inlineArray:
        throw JavaTranslationError.unsupportedSwiftType(swiftType)
      }
    }

    private func translateGenericTypeParameter(
      _ swiftType: SwiftType,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
    ) throws -> JavaType {
      switch swiftType {
      case .nominal(let nominalType):
        let nominalTypeName = nominalType.nominalTypeDecl.qualifiedName

        if let knownType = nominalType.asKnownType {
          switch knownType {
          case .optional(let wrapped):
            if let wrappedKnownKind = wrapped.asNominalTypeDeclaration?.knownTypeKind,
              let javaType = JNIJavaTypeTranslator.translate(knownType: wrappedKnownKind, config: self.config),
              let optionalType = javaType.optionalType
            {
              return .class(package: nil, name: optionalType)
            }

            let wrappedType = try translateGenericTypeParameter(
              wrapped,
              genericParameters: genericParameters,
              genericRequirements: genericRequirements,
            )
            return .optional(wrappedType)

          case .array(let element):
            let elementJavaType = try translateGenericTypeParameter(
              element,
              genericParameters: genericParameters,
              genericRequirements: genericRequirements,
            )
            return .array(elementJavaType)

          case .dictionary(let key, let value):
            let keyJavaType = try translateGenericTypeParameter(
              key,
              genericParameters: genericParameters,
              genericRequirements: genericRequirements,
            )
            let valueJavaType = try translateGenericTypeParameter(
              value,
              genericParameters: genericParameters,
              genericRequirements: genericRequirements,
            )
            return .swiftDictionaryMap(keyJavaType, valueJavaType)

          case .set(let element):
            let elementJavaType = try translateGenericTypeParameter(
              element,
              genericParameters: genericParameters,
              genericRequirements: genericRequirements,
            )
            return .swiftSet(elementJavaType)

          case .foundationDate, .essentialsDate:
            return .class(package: nil, name: "Date")

          case .foundationData, .essentialsData:
            return .class(package: nil, name: "Data")

          case .foundationDataProtocol, .essentialsDataProtocol:
            return .class(package: nil, name: "DataProtocol")

          case .foundationURL, .essentialsURL:
            return .class(package: nil, name: "URL")

          case .foundationUUID, .essentialsUUID:
            return .javaUtilUUID

          default:
            guard let javaType = JNIJavaTypeTranslator.translate(knownType: knownType.kind, config: self.config) else {
              throw JavaTranslationError.unsupportedSwiftType(swiftType)
            }
            return javaType.boxedType
          }
        }

        if nominalType.isSwiftJavaWrapper {
          guard let javaType = nominalTypeName.parseJavaClassFromSwiftJavaName(in: self.javaClassLookupTable) else {
            throw JavaTranslationError.wrappedJavaClassTranslationNotProvided(swiftType)
          }
          return javaType
        }

        // We assume this is a JExtract class.
        let typeParameters =
          try nominalType.genericArguments.map { swiftType in
            try translateGenericTypeParameter(
              swiftType,
              genericParameters: genericParameters,
              genericRequirements: genericRequirements,
            )
          }

        return .class(
          package: moduleJavaPackages[nominalType.nominalTypeDecl.moduleName],
          name: nominalTypeName,
          typeParameters: typeParameters,
        )

      case .genericParameter(let generic):
        if let concreteTy = swiftType.typeIn(
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
        ) {
          return try translateGenericTypeParameter(
            concreteTy,
            genericParameters: genericParameters,
            genericRequirements: genericRequirements,
          )
        }
        return .class(package: nil, name: generic.name)

      case .tuple(let elements) where elements.count == 1:
        return try translateGenericTypeParameter(
          elements[0].type,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements
        )

      case .tuple(let elements):
        let elementJavaTypes = try elements.map { element in
          try translateGenericTypeParameter(
            element.type,
            genericParameters: genericParameters,
            genericRequirements: genericRequirements
          )
        }
        return .tuple(elementTypes: elementJavaTypes)

      case .metatype, .function, .existential, .opaque, .composite, .inlineArray:
        throw JavaTranslationError.unsupportedSwiftType(swiftType)
      }
    }

    /// - Parameter: methodName is necessary because we may need to form an ad-hoc one off type if e.g. named tuples are used.
    func translateTupleResult(
      methodName: String,
      elements: [SwiftTupleElement],
      resultName: String = "result",
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
    ) throws -> TranslatedResult {
      var outParameters: [OutParameter] = []
      var elementOutParamNames: [String] = []
      var elementConversions: [JavaNativeConversionStep] = []
      var elementJavaTypes: [JavaType] = []

      for (idx, element) in elements.enumerated() {
        let outParamName = "\(resultName)_\(idx)$"

        // Determine the Java type for this element
        let elementResult = try translateResult(
          swiftType: element.type,
          methodName: methodName,
          resultName: outParamName,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
        )

        // out names are always ...$N, no need to use real named tuple names here, this is just for the thunk
        elementOutParamNames.append(outParamName)
        outParameters.append(contentsOf: elementResult.outParameters)

        if !elementResult.nativeJavaType.isVoid {
          let arrayType: JavaType = .array(elementResult.nativeJavaType)
          outParameters.append(
            OutParameter(name: outParamName, type: arrayType, allocation: .newArray(elementResult.nativeJavaType, size: 1))
          )
          elementConversions.append(elementResult.conversion)
        } else {
          elementConversions.append(.placeToVar(elementResult.conversion, name: "\(resultName)_\(idx)"))
        }
        elementJavaTypes.append(elementResult.javaType)
      }

      let isNamedTuple = elements.contains { $0.label != nil }
      let names = elements.enumerated().map { idx, element in
        if let label = element.label {
          label
        } else {
          "$\(idx)"
        }
      }

      let tupleElements: [(outParamName: String, elementConversion: JavaNativeConversionStep)] =
        zip(elementOutParamNames, elementConversions).map { ($0, $1) }

      let javaResultType: JavaType =
        if isNamedTuple {
          .labeledTuple(methodName, names: names, elementTypes: elementJavaTypes)
        } else {
          .tuple(elementTypes: elementJavaTypes)
        }

      let javaNativeConversionStep: JavaNativeConversionStep =
        .tupleFromOutParams(
          tupleClassName: "\(javaResultType)",
          elements: tupleElements
        )

      // Collect annotations from tuple elements - if any element is @Unsigned,
      // propagate that to the method level
      var tupleAnnotations: [JavaAnnotation] = []
      for element in elements {
        let elementAnnotations = getJavaTypeAnnotations(swiftType: element.type, config: config)
        for annotation in elementAnnotations where !tupleAnnotations.contains(annotation) {
          tupleAnnotations.append(annotation)
        }
      }

      return TranslatedResult(
        javaType: javaResultType,
        nativeJavaType: .void,
        annotations: tupleAnnotations,
        outParameters: outParameters,
        conversion: javaNativeConversionStep
      )
    }

    func translateOptionalResult(
      wrappedType swiftType: SwiftType,
      methodName: String,
      resultName: String,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
    ) throws -> TranslatedResult {
      let discriminatorName = "\(resultName)$_discriminator$"

      let parameterAnnotations: [JavaAnnotation] = getJavaTypeAnnotations(swiftType: swiftType, config: config)

      switch swiftType {
      case .nominal(let nominalType):
        let nominalTypeName = nominalType.nominalTypeDecl.qualifiedName
        if let knownType = nominalType.nominalTypeDecl.knownTypeKind {
          if let javaType = JNIJavaTypeTranslator.translate(knownType: knownType, config: self.config),
            javaType.implementsJavaValue
          {
            guard let returnType = javaType.optionalType, let optionalClass = javaType.optionalWrapperType else {
              break
            }

            // Check if we can fit the value and a discriminator byte in a primitive.
            // so the return JNI value will be (value, discriminator)
            if let nextIntergralTypeWithSpaceForByte = javaType.nextIntergralTypeWithSpaceForByte {
              return TranslatedResult(
                javaType: .class(package: nil, name: returnType),
                nativeJavaType: nextIntergralTypeWithSpaceForByte.javaType,
                annotations: parameterAnnotations,
                outParameters: [],
                conversion: .combinedValueToOptional(
                  .placeholder,
                  nextIntergralTypeWithSpaceForByte.javaType,
                  resultName: resultName,
                  valueType: javaType,
                  valueSizeInBytes: nextIntergralTypeWithSpaceForByte.valueBytes,
                  optionalType: optionalClass,
                ),
              )
            } else {
              // Otherwise, we return the result as normal, but
              // use an indirect return for the discriminator.
              return TranslatedResult(
                javaType: .class(package: nil, name: returnType),
                nativeJavaType: javaType,
                annotations: parameterAnnotations,
                outParameters: [
                  OutParameter(name: discriminatorName, type: .array(.byte), allocation: .newArray(.byte, size: 1))
                ],
                conversion: .toOptionalFromIndirectReturn(
                  discriminatorName: .constant(discriminatorName),
                  optionalClass: optionalClass,
                  nativeResultJavaType: javaType,
                  toValue: .placeholder,
                  resultName: resultName,
                ),
              )
            }
          }
        }

        if nominalType.isSwiftJavaWrapper {
          guard let javaType = nominalTypeName.parseJavaClassFromSwiftJavaName(in: self.javaClassLookupTable) else {
            throw JavaTranslationError.wrappedJavaClassTranslationNotProvided(swiftType)
          }
          return TranslatedResult(
            javaType: javaType,
            nativeJavaType: javaType,
            annotations: parameterAnnotations,
            outParameters: [],
            conversion: .placeholder
          )
        }

      case .tuple:
        break

      default:
        throw JavaTranslationError.unsupportedSwiftType(swiftType)
      }

      // Common indirect conversion
      var javaType = try translateGenericTypeParameter(
        swiftType,
        genericParameters: genericParameters,
        genericRequirements: genericRequirements,
      )

      let wrappedValueResult = try translateResult(
        swiftType: swiftType,
        methodName: methodName,
        resultName: resultName + "Wrapped$",
        genericParameters: genericParameters,
        genericRequirements: genericRequirements,
      )

      // The optional wraps the value itself: an array of primitives is the `long[]` the native method
      // returned, not `java.lang.Long[]`, and a labeled tuple is its generated `LabeledTuple_…` class,
      // which is printed because the result type names it.
      if case .array(let element) = wrappedValueResult.javaType, element.isPrimitive {
        javaType = wrappedValueResult.javaType
      } else if wrappedValueResult.javaType.isSwiftJavaLabeledTuple {
        javaType = wrappedValueResult.javaType
      }

      let returnType = JavaType.optional(javaType)
      return TranslatedResult(
        javaType: returnType,
        nativeJavaType: wrappedValueResult.nativeJavaType,
        annotations: parameterAnnotations,
        outParameters: [
          OutParameter(name: discriminatorName, type: .array(.byte), allocation: .newArray(.byte, size: 1))
        ] + wrappedValueResult.outParameters,
        conversion: .toOptionalFromIndirectReturn(
          discriminatorName: .constant(discriminatorName),
          optionalClass: "Optional",
          nativeResultJavaType: wrappedValueResult.nativeJavaType,
          toValue: wrappedValueResult.conversion,
          resultName: resultName
        )
      )
    }

    func translateArrayParameter(
      elementType: SwiftType,
      parameterName: String,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
      lambdaNames: JavaLambdaParameterNames = JavaLambdaParameterNames(),
    ) throws -> TranslatedParameter {
      let parameterAnnotations: [JavaAnnotation] = getJavaTypeAnnotations(swiftType: elementType, config: config)

      switch elementType {
      case .nominal(let nominalType) where nominalType.nominalTypeDecl.knownTypeKind == .array:
        guard let fullKnownType = nominalType.asKnownType else {
          throw JavaTranslationError.unsupportedSwiftType(elementType)
        }

        guard case .array(let innerElement) = fullKnownType else {
          throw JavaTranslationError.unsupportedSwiftType(elementType)
        }

        let rowName = lambdaNames.next("row")
        let innerParam = try translateArrayParameter(
          elementType: innerElement,
          parameterName: parameterName,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
          lambdaNames: lambdaNames
        )
        let innerJavaType = innerParam.parameter.type.javaType
        let nonNull = JavaNativeConversionStep.requireNonNull(.placeholder, message: "\(parameterName) must not be null")
        if case .requireNonNull(.placeholder, _) = innerParam.conversion {
          return TranslatedParameter(
            parameter: JavaParameter(name: parameterName, type: .array(innerJavaType), annotations: parameterAnnotations),
            conversion: nonNull
          )
        }
        // Rows of wrapped values: convert each row to its pointers, like a one-dimensional array.
        return TranslatedParameter(
          parameter: JavaParameter(name: parameterName, type: .array(innerJavaType), annotations: parameterAnnotations),
          conversion: .method(
            .method(
              .arraysStream(nonNull),
              function: "map",
              arguments: [.lambda(args: [rowName], body: .replacingPlaceholder(innerParam.conversion, placeholder: rowName))]
            ),
            function: "toArray",
            arguments: [.constant("\(innerJavaType.replacingArrayElement(with: .long))[]::new")]
          )
        )

      case .nominal(let nominalType):
        if let knownType = nominalType.nominalTypeDecl.knownTypeKind {
          guard let javaType = JNIJavaTypeTranslator.translate(knownType: knownType, config: self.config) else {
            throw JavaTranslationError.unsupportedSwiftType(elementType)
          }

          return TranslatedParameter(
            parameter: JavaParameter(name: parameterName, type: .array(javaType), annotations: parameterAnnotations),
            conversion: .requireNonNull(.placeholder, message: "\(parameterName) must not be null"),
          )
        }

        guard !nominalType.isSwiftJavaWrapper else {
          throw JavaTranslationError.unsupportedSwiftType(elementType)
        }

        let javaType = try translateGenericTypeParameter(
          elementType,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
        )
        // Assume JExtract imported class
        return TranslatedParameter(
          parameter: JavaParameter(
            name: parameterName,
            type: .array(javaType),
            annotations: parameterAnnotations,
          ),
          conversion: .method(
            .method(
              .arraysStream(.requireNonNull(.placeholder, message: "\(parameterName) must not be null")),
              function: "mapToLong",
              arguments: [.constant("\(javaType)::$memoryAddress")],
            ),
            function: "toArray",
            arguments: [],
          ),
        )

      default:
        throw JavaTranslationError.unsupportedSwiftType(elementType)
      }
    }

    func translateArrayResult(
      elementType: SwiftType,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
      lambdaNames: JavaLambdaParameterNames = JavaLambdaParameterNames(),
    ) throws -> TranslatedResult {
      let annotations: [JavaAnnotation] = getJavaTypeAnnotations(swiftType: elementType, config: config)

      switch elementType {
      case .nominal(let nominalType) where nominalType.nominalTypeDecl.knownTypeKind == .array:
        guard let fullKnownType = nominalType.asKnownType else {
          throw JavaTranslationError.unsupportedSwiftType(elementType)
        }

        guard case .array(let innerElement) = fullKnownType else {
          throw JavaTranslationError.unsupportedSwiftType(elementType)
        }

        let rowName = lambdaNames.next("row")
        let innerResult = try translateArrayResult(
          elementType: innerElement,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
          lambdaNames: lambdaNames
        )
        if case .placeholder = innerResult.conversion {
          return TranslatedResult(
            javaType: .array(innerResult.javaType),
            nativeJavaType: .array(innerResult.javaType),
            annotations: annotations,
            outParameters: [],
            conversion: .placeholder
          )
        }
        // Rows of wrapped values: wrap each row's pointers, like a one-dimensional array.
        return TranslatedResult(
          javaType: .array(innerResult.javaType),
          nativeJavaType: .array(innerResult.nativeJavaType),
          annotations: annotations,
          outParameters: [],
          conversion: .method(
            .method(
              .arraysStream(.placeholder),
              function: "map",
              arguments: [.lambda(args: [rowName], body: .replacingPlaceholder(innerResult.conversion, placeholder: rowName))]
            ),
            function: "toArray",
            // Erased like the one-dimensional case: Java has no generic array creation (`Box<Long>[][]::new`).
            arguments: [.constant("\(innerResult.javaType.erasingTypeArguments)[]::new")]
          )
        )

      case .nominal(let nominalType):
        let nominalTypeName = nominalType.nominalTypeDecl.qualifiedName
        if let knownType = nominalType.nominalTypeDecl.knownTypeKind {
          guard let javaType = JNIJavaTypeTranslator.translate(knownType: knownType, config: self.config) else {
            throw JavaTranslationError.unsupportedSwiftType(elementType)
          }

          return TranslatedResult(
            javaType: .array(javaType),
            nativeJavaType: .array(javaType),
            annotations: annotations,
            outParameters: [],
            conversion: .placeholder,
          )
        }

        if nominalType.isSwiftJavaWrapper {
          guard let javaType = nominalTypeName.parseJavaClassFromSwiftJavaName(in: self.javaClassLookupTable) else {
            throw JavaTranslationError.wrappedJavaClassTranslationNotProvided(elementType)
          }

          return TranslatedResult(
            javaType: .array(javaType),
            nativeJavaType: .array(javaType),
            annotations: annotations,
            outParameters: [],
            conversion: .placeholder
          )
        }

        let javaType = try translateGenericTypeParameter(
          elementType,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements,
        )
        // We assume this is a JExtract class.
        let pointerName = lambdaNames.next("pointer")
        return TranslatedResult(
          javaType: .array(javaType),
          nativeJavaType: .array(.long),
          annotations: annotations,
          outParameters: [],
          conversion: .method(
            .method(
              .arraysStream(.placeholder),
              function: "mapToObj",
              arguments: [
                .lambda(
                  args: [pointerName],
                  body: .wrapMemoryAddressUnsafe(.constant(pointerName), javaType, arena: resultArenaName),
                )
              ],
            ),
            function: "toArray",
            arguments: [.constant("\(javaType.fullyQualifiedClassName!)[]::new")]
          )
        )

      default:
        throw JavaTranslationError.unsupportedSwiftType(elementType)
      }
    }

    func javaTypeForDictionaryComponent(
      _ swiftType: SwiftType,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
    ) throws -> JavaType {
      switch swiftType {
      case let .tuple(elements):
        if elements.count != 1 { throw JavaTranslationError.unsupportedSwiftType(swiftType) }
      default:
        break
      }

      return try translateGenericTypeParameter(
        swiftType,
        genericParameters: genericParameters,
        genericRequirements: genericRequirements,
      )
    }

    func translateDictionaryParameter(
      keyType: SwiftType,
      valueType: SwiftType,
      parameterName: String,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
    ) throws -> TranslatedParameter {
      let keyJavaType = try javaTypeForDictionaryComponent(
        keyType,
        genericParameters: genericParameters,
        genericRequirements: genericRequirements,
      )
      let valueJavaType = try javaTypeForDictionaryComponent(
        valueType,
        genericParameters: genericParameters,
        genericRequirements: genericRequirements,
      )
      let dictType = JavaType.swiftDictionaryMap(keyJavaType, valueJavaType)

      return TranslatedParameter(
        parameter: JavaParameter(name: parameterName, type: dictType),
        conversion: .method(
          .requireNonNull(.placeholder, message: "\(parameterName) must not be null"),
          function: "$memoryAddress",
          arguments: [],
        ),
      )
    }

    func translateDictionaryResult(
      keyType: SwiftType,
      valueType: SwiftType,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
    ) throws -> TranslatedResult {
      let keyJavaType = try javaTypeForDictionaryComponent(
        keyType,
        genericParameters: genericParameters,
        genericRequirements: genericRequirements,
      )
      let valueJavaType = try javaTypeForDictionaryComponent(
        valueType,
        genericParameters: genericParameters,
        genericRequirements: genericRequirements,
      )
      let dictType = JavaType.swiftDictionaryMap(keyJavaType, valueJavaType)

      return TranslatedResult(
        javaType: dictType,
        nativeJavaType: .long,
        outParameters: [],
        conversion: .wrapMemoryAddressUnsafe(.placeholder, dictType, arena: resultArenaName),
      )
    }

    func translateSetParameter(
      elementType: SwiftType,
      parameterName: String,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
    ) throws -> TranslatedParameter {
      let elementJavaType = try javaTypeForDictionaryComponent(
        elementType,
        genericParameters: genericParameters,
        genericRequirements: genericRequirements,
      )
      let setType = JavaType.swiftSet(elementJavaType)

      return TranslatedParameter(
        parameter: JavaParameter(name: parameterName, type: setType),
        conversion: .method(
          .requireNonNull(.placeholder, message: "\(parameterName) must not be null"),
          function: "$memoryAddress",
          arguments: [],
        ),
      )
    }

    func translateSetResult(
      elementType: SwiftType,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement],
    ) throws -> TranslatedResult {
      let elementJavaType = try javaTypeForDictionaryComponent(
        elementType,
        genericParameters: genericParameters,
        genericRequirements: genericRequirements,
      )
      let setType = JavaType.swiftSet(elementJavaType)

      return TranslatedResult(
        javaType: setType,
        nativeJavaType: .long,
        outParameters: [],
        conversion: .wrapMemoryAddressUnsafe(.placeholder, setType, arena: resultArenaName),
      )
    }
  }

  struct TranslatedEnumCase {
    /// The corresponding Java case class (CamelCased)
    let name: String

    /// The oringinal enum case.
    let original: ExtractedEnumCase

    /// A list of the translated associated values
    let parameters: [JavaParameter]

    let getAsCaseFunction: ExtractedFunc?

    /// Returns whether the associated values require an arena
    let requiresSwiftArena: Bool
  }

  struct TranslatedFunctionDecl {
    /// Java function name
    var name: String

    var isStatic: Bool

    var isThrowing: Bool

    /// The Java exception type for functions with typed throws of an extracted error type, `nil` otherwise.
    var thrownJavaType: JavaType?

    var isAsync: Bool

    var isIsolated: Bool

    var isImplicitlyAsync: Bool

    /// The name of the native function
    var nativeFunctionName: String

    /// The name of the Java parent scope this function is declared in
    var parentName: SwiftQualifiedTypeName

    /// Functional interfaces required for the Java method.
    var functionTypes: [TranslatedFunctionType]

    /// Function signature of the Java function the user will call
    var translatedFunctionSignature: TranslatedFunctionSignature

    /// Function signature of the native function that will be implemented by Swift
    var nativeFunctionSignature: NativeFunctionSignature

    /// Annotations to include on the Java function declaration
    var annotations: [JavaAnnotation] {
      self.translatedFunctionSignature.annotations
    }

    func throwsClause() -> String {
      let isSyncThrowing = !(isAsync || isIsolated || isImplicitlyAsync)
      let thrownException = (isSyncThrowing ? thrownJavaType?.fullyQualifiedClassName : nil) ?? "Exception"
      guard !translatedFunctionSignature.exceptions.isEmpty else {
        return isThrowing && isSyncThrowing ? " throws \(thrownException)" : ""
      }

      let signatureExceptions = translatedFunctionSignature.exceptions.compactMap(\.type.className).joined(
        separator: ", "
      )
      return " throws \(signatureExceptions)\(isThrowing ? ", \(thrownException)" : "")"
    }
  }

  struct TranslatedFunctionSignature {
    var selfParameter: TranslatedParameter?
    var selfTypeParameter: TranslatedParameter?
    var parameters: [TranslatedParameter]
    var result: TranslatedResult
    var requiresSwiftArena: Bool
    var exceptions: [JavaExceptionType]

    // if the result type implied any annotations,
    // propagate them onto the function the result is returned from
    var annotations: [JavaAnnotation] {
      self.result.annotations
    }
  }

  /// Represent a Swift API parameter translated to Java.
  struct TranslatedParameter {
    let parameter: JavaParameter
    let conversion: JavaNativeConversionStep

    var asyncValueName: String { "\(parameter.name)$value" }
  }

  /// Represent a Swift API result translated to Java.
  struct TranslatedResult {
    var javaType: JavaType

    /// result type of native function
    var nativeJavaType: JavaType

    /// Java annotations that should be propagated from the result type onto the method
    var annotations: [JavaAnnotation] = []

    var outParameters: [OutParameter]

    /// Represents how to convert the Java native result into a user-facing result.
    var conversion: JavaNativeConversionStep
  }

  struct OutParameter {
    enum Allocation {
      case newArray(JavaType, size: Int)
      case new
      case asyncResultSink(JavaNativeConversionStep)

      func render(type: JavaType, printer: inout JavaPrinter) -> String {
        switch self {
        case .newArray(let javaType, let size):
          // For array element types like byte[], we need "new byte[size][]"
          // not "new byte[][size]"
          var baseType = javaType
          var extraDimensions = ""
          while case .array(let inner) = baseType {
            extraDimensions += "[]"
            baseType = inner
          }
          return "new \(baseType)[\(size)]\(extraDimensions)"

        case .new:
          return "new \(type)()"

        case .asyncResultSink(let conversion):
          let typeName = type.fullyQualifiedClassName!
          if conversion.requiresSwiftArena {
            let mapper = JavaNativeConversionStep.lambda(args: ["futureResult$", ArenaParameterName.asyncResult], body: conversion)
            return "\(typeName).create(\(ArenaParameterName.caller), \(mapper.render(&printer, "futureResult$")))"
          } else {
            let mapper = JavaNativeConversionStep.lambda(args: ["futureResult$"], body: conversion)
            return "\(typeName).create(\(mapper.render(&printer, "futureResult$")))"
          }
        }
      }
    }

    let name: String
    let type: JavaType
    let allocation: Allocation
  }

  /// Represent a Swift closure type in the user facing Java API.
  ///
  /// Closures are translated to named functional interfaces in Java.
  struct TranslatedFunctionType {
    var name: String
    var parameters: [TranslatedParameter]
    var result: TranslatedResult
    var swiftType: SwiftFunctionType

    var isEscaping: Bool { swiftType.isEscaping }

    /// Represents this `TranslatedFunctionType` if we need to create a synthetic protocol
    /// to handle the cross-language call to the function (closure).
    ///
    /// E.g. if the function type we're in is `@escaping` we need to create an
    /// interface on the Java side to represent it, and a Swift side wrapper to
    /// retain/wrap it, that will be then called into from the escaping Swift-side
    /// closure we forward to the downcall target.
    var syntheticClosureType: SyntheticEscapingClosureFunctionType?
  }

  /// Describes how to convert values between Java types and the native Java function
  enum JavaNativeConversionStep {
    /// The value being converted
    case placeholder

    case constant(String)

    /// `input_component`
    case combinedName(component: String)

    // Convert the results of the inner steps to a comma separated list.
    indirect case commaSeparated([JavaNativeConversionStep])

    /// `value.$memoryAddress()`
    indirect case valueMemoryAddress(JavaNativeConversionStep)

    /// `value.$typeMetadataAddress()`
    indirect case typeMetadataAddress(JavaNativeConversionStep)

    /// Call `new \(Type)(\(placeholder), swiftArena)`
    indirect case constructSwiftValue(JavaNativeConversionStep, JavaType, arena: String)

    /// Call `new \(Type)(\(placeholder))`
    indirect case constructJavaClass(JavaNativeConversionStep, JavaType)

    /// Call the `MyType.wrapMemoryAddressUnsafe` in order to wrap a memory address using the Java binding type
    indirect case wrapMemoryAddressUnsafe(JavaNativeConversionStep, JavaType, arena: String)

    indirect case call(JavaNativeConversionStep, function: String)

    indirect case method(JavaNativeConversionStep, function: String, arguments: [JavaNativeConversionStep] = [])

    indirect case member(JavaNativeConversionStep, field: String)

    case isOptionalPresent

    indirect case combinedValueToOptional(
      JavaNativeConversionStep,
      JavaType,
      resultName: String,
      valueType: JavaType,
      valueSizeInBytes: Int,
      optionalType: String,
    )

    indirect case ternary(
      JavaNativeConversionStep,
      thenExp: JavaNativeConversionStep,
      elseExp: JavaNativeConversionStep,
    )

    indirect case equals(JavaNativeConversionStep, JavaNativeConversionStep)

    indirect case subscriptOf(JavaNativeConversionStep, arguments: [JavaNativeConversionStep])

    static func toOptionalFromIndirectReturn(
      discriminatorName: JavaNativeConversionStep,
      optionalClass: String,
      nativeResultJavaType: JavaType,
      toValue valueConversion: JavaNativeConversionStep,
      resultName: String,
    ) -> JavaNativeConversionStep {
      .aggregate(
        variable: nativeResultJavaType.isVoid ? nil : (name: "\(resultName)$", type: nativeResultJavaType),
        [
          .ternary(
            .equals(
              .subscriptOf(discriminatorName, arguments: [.constant("0")]),
              .constant("1"),
            ),
            thenExp: .method(.constant(optionalClass), function: "of", arguments: [valueConversion]),
            elseExp: .method(.constant(optionalClass), function: "empty"),
          )
        ],
      )
    }

    /// Perform multiple conversions using the same input.
    case aggregate(variable: (name: String, type: JavaType)? = nil, [JavaNativeConversionStep])

    indirect case ifStatement(
      JavaNativeConversionStep,
      thenExp: JavaNativeConversionStep,
      elseExp: JavaNativeConversionStep? = nil,
    )

    /// Access a member of the value
    indirect case replacingPlaceholder(JavaNativeConversionStep, placeholder: String)

    /// `(args) -> { return body; }`
    indirect case lambda(args: [String] = [], body: JavaNativeConversionStep)

    /// Prints the conversion step, ignoring the output.
    indirect case print(JavaNativeConversionStep)

    indirect case requireNonNull(JavaNativeConversionStep, message: String)

    /// Constructs a TupleN from out-parameter arrays.
    /// E.g. `new Tuple2<>(result_0$[0], result_1$[0])`
    case tupleFromOutParams(tupleClassName: String, elements: [(outParamName: String, elementConversion: JavaNativeConversionStep)])

    indirect case placeToVar(JavaNativeConversionStep, name: String, type: JavaType? = nil)

    /// `Arrays.stream(args)`
    static func arraysStream(_ argument: JavaNativeConversionStep) -> JavaNativeConversionStep {
      .method(.constant("Arrays"), function: "stream", arguments: [argument])
    }

    /// Returns the conversion string applied to the placeholder.
    func render(_ printer: inout JavaPrinter, _ placeholder: String) -> String {
      // NOTE: 'printer' is used if the conversion wants to cause side-effects.
      // E.g. storing a temporary values into a variable.
      switch self {
      case .placeholder:
        return placeholder

      case .constant(let value):
        return value

      case .combinedName(let component):
        return "\(placeholder)_\(component)"

      case .commaSeparated(let list):
        return list.map({ $0.render(&printer, placeholder) }).joined(separator: .comma)

      case .valueMemoryAddress:
        return "\(placeholder).$memoryAddress()"

      case .typeMetadataAddress(let inner):
        let inner = inner.render(&printer, placeholder)
        return "\(inner).$typeMetadataAddress()"

      case .constructSwiftValue(let inner, let javaType, let arena):
        let inner = inner.render(&printer, placeholder)
        return "new \(javaType)(\(inner), \(arena))"

      case .wrapMemoryAddressUnsafe(let inner, let javaType, let arena):
        let inner = inner.render(&printer, placeholder)
        guard case .class(_, _, let typeParameters) = javaType else {
          fatalError("\(javaType) is not class.")
        }
        let genericClause =
          if !typeParameters.isEmpty {
            "<\(typeParameters.map(\.description).joined(separator: .comma))>"
          } else {
            ""
          }
        return "\(javaType.fullyQualifiedClassName!).\(genericClause)wrapMemoryAddressUnsafe(\(inner), \(arena))"

      case .constructJavaClass(let inner, let javaType):
        let inner = inner.render(&printer, placeholder)
        return "new \(javaType)(\(inner))"

      case .call(let inner, let function):
        let inner = inner.render(&printer, placeholder)
        return "\(function)(\(inner))"

      case .isOptionalPresent:
        return "(byte) (\(placeholder).isPresent() ? 1 : 0)"

      case .method(let inner, let methodName, let arguments):
        let inner = inner.render(&printer, placeholder)
        let args = arguments.map { $0.render(&printer, placeholder) }
        let argsStr = args.joined(separator: .comma)
        return "\(inner).\(methodName)(\(argsStr))"

      case .member(let inner, let fieldName):
        let inner = inner.render(&printer, placeholder)
        return "\(inner).\(fieldName)"

      case .combinedValueToOptional(
        let combined,
        let combinedType,
        let resultName,
        let valueType,
        let valueSizeInBytes,
        let optionalType,
      ):
        let combined = combined.render(&printer, placeholder)
        printer.print(
          """
          \(combinedType) \(resultName)_combined$ = \(combined);
          byte \(resultName)_discriminator$ = (byte) (\(resultName)_combined$ & 0xFF);
          """
        )

        if valueType == .boolean {
          printer.print("boolean \(resultName)_value$ = ((byte) (\(resultName)_combined$ >> 8)) != 0;")
        } else {
          printer.print(
            "\(valueType) \(resultName)_value$ = (\(valueType)) (\(resultName)_combined$ >> \(valueSizeInBytes * 8));"
          )
        }

        return "\(resultName)_discriminator$ == 1 ? \(optionalType).of(\(resultName)_value$) : \(optionalType).empty()"

      case .ternary(let cond, let thenExp, let elseExp):
        let cond = cond.render(&printer, placeholder)
        let thenExp = thenExp.render(&printer, placeholder)
        let elseExp = elseExp.render(&printer, placeholder)
        return "(\(cond)) ? \(thenExp) : \(elseExp)"

      case .equals(let lhs, let rhs):
        let lhs = lhs.render(&printer, placeholder)
        let rhs = rhs.render(&printer, placeholder)
        return "\(lhs) == \(rhs)"

      case .subscriptOf(let inner, let arguments):
        let inner = inner.render(&printer, placeholder)
        let arguments = arguments.map { $0.render(&printer, placeholder) }
        return "\(inner)[\(arguments.joined(separator: .comma))]"

      case .aggregate(let variable, let steps):
        precondition(!steps.isEmpty, "Aggregate must contain steps")
        let toExplode: String
        if let variable {
          printer.print("\(variable.type) \(variable.name) = \(placeholder);")
          toExplode = variable.name
        } else {
          toExplode = placeholder
        }
        let steps = steps.map {
          $0.render(&printer, toExplode)
        }
        return steps.last!

      case .ifStatement(let cond, let thenExp, let elseExp):
        let cond = cond.render(&printer, placeholder)
        printer.printIfBlock("\(cond)") { printer in
          printer.print(thenExp.render(&printer, placeholder))
        }
        if let elseExp {
          printer.printBraceBlock("else") { printer in
            printer.print(elseExp.render(&printer, placeholder))
          }
        }

        return ""

      case .replacingPlaceholder(let inner, let placeholder):
        return inner.render(&printer, placeholder)

      case .lambda(let args, let body):
        var printer = JavaPrinter(options: printer.options)
        printer.printBraceBlock("(\(args.joined(separator: .comma))) ->") { printer in
          let body = body.render(&printer, placeholder)
          if !body.isEmpty {
            printer.print("return \(body);")
          } else {
            printer.print("return;")
          }
        }
        return printer.finalize()

      case .print(let inner):
        let inner = inner.render(&printer, placeholder)
        printer.print("\(inner);")
        return ""

      case .requireNonNull(let inner, let message):
        let inner = inner.render(&printer, placeholder)
        return #"Objects.requireNonNull(\#(inner), "\#(message)")"#

      case .tupleFromOutParams(let tupleClassName, let elements):
        var args: [String] = []
        for element in elements {
          let converted = element.elementConversion.render(&printer, "\(element.outParamName)[0]")
          args.append(converted)
        }
        return "new \(tupleClassName)(\(args.joined(separator: .comma)))"

      case .placeToVar(let inner, let name, let type):
        let inner = inner.render(&printer, placeholder)
        let type = type?.description ?? "var"
        printer.print("\(type) \(name) = \(inner);")
        return name
      }
    }

    /// Whether the conversion uses SwiftArena.
    var requiresSwiftArena: Bool {
      switch self {
      case .placeholder, .constant, .isOptionalPresent, .combinedName:
        return false

      case .constructSwiftValue, .wrapMemoryAddressUnsafe:
        return true

      case .constructJavaClass(let inner, _):
        return inner.requiresSwiftArena

      case .valueMemoryAddress(let inner):
        return inner.requiresSwiftArena

      case .typeMetadataAddress(let inner):
        return inner.requiresSwiftArena

      case .commaSeparated(let list):
        return list.contains(where: { $0.requiresSwiftArena })

      case .method(let inner, _, let args):
        return inner.requiresSwiftArena || args.contains(where: \.requiresSwiftArena)

      case .member(let inner, _):
        return inner.requiresSwiftArena

      case .combinedValueToOptional(let inner, _, _, _, _, _):
        return inner.requiresSwiftArena

      case .ternary(let cond, let thenExp, let elseExp):
        return cond.requiresSwiftArena || thenExp.requiresSwiftArena || elseExp.requiresSwiftArena

      case .equals(let lhs, let rhs):
        return lhs.requiresSwiftArena || rhs.requiresSwiftArena

      case .subscriptOf(let inner, _):
        return inner.requiresSwiftArena

      case .aggregate(_, let steps):
        return steps.contains(where: \.requiresSwiftArena)

      case .ifStatement(let cond, let thenExp, let elseExp):
        return cond.requiresSwiftArena || thenExp.requiresSwiftArena || (elseExp?.requiresSwiftArena ?? false)

      case .call(let inner, _):
        return inner.requiresSwiftArena

      case .replacingPlaceholder(let inner, _):
        return inner.requiresSwiftArena

      case .lambda(_, let body):
        return body.requiresSwiftArena

      case .print(let inner):
        return inner.requiresSwiftArena

      case .requireNonNull(let inner, _):
        return inner.requiresSwiftArena

      case .tupleFromOutParams(_, let elements):
        return elements.contains(where: { $0.elementConversion.requiresSwiftArena })

      case .placeToVar(let inner, _, _):
        return inner.requiresSwiftArena
      }
    }
  }

  enum JavaTranslationError: Error {
    case unsupportedAsyncMutation
    case unsupportedAsyncBuffer

    case unsupportedSwiftType(SwiftType, fileID: String, line: Int)

    static func unsupportedSwiftType(
      _ type: SwiftType,
      _fileID: String = #fileID,
      _line: Int = #line,
    ) -> JavaTranslationError {
      .unsupportedSwiftType(type, fileID: _fileID, line: _line)
    }

    case unsupportedSwiftType(known: SwiftKnownType, fileID: String, line: Int)
    static func unsupportedSwiftType(
      known type: SwiftKnownType,
      _fileID: String = #fileID,
      _line: Int = #line,
    ) -> JavaTranslationError {
      .unsupportedSwiftType(known: type, fileID: _fileID, line: _line)
    }

    /// The user has not supplied a mapping from `SwiftType` to
    /// a java class.
    case wrappedJavaClassTranslationNotProvided(SwiftType)

    // FIXME: Remove once we support protocol variables
    case protocolVariablesNotSupported

    case protocolStaticRequirementsNotSupported

    /// We cannot generate interface wrappers for
    /// protocols that we unable to be jextracted.
    case protocolWasNotExtracted

    /// Returning `any P` / `some P` is only supported when `P` is a single
    /// jextracted protocol.
    case cannotReturnNonExtractedProtocol(SwiftType)

    /// Dictionary type requires exactly two generic type arguments (key and value).
    case dictionaryRequiresKeyAndValueTypes(SwiftType)

    /// Set type requires exactly one generic type argument (element).
    case setRequiresElementType(SwiftType)

    /// Empty tuples are not supported in lowering, they should be treated as Void
    case emptyTuple(file: String, line: Int)
    static func emptyTuple(
      _file: String = #fileID,
      _line: Int = #line
    ) -> JavaTranslationError {
      .emptyTuple(file: _file, line: _line)
    }
  }
}

extension JavaType {
  /// This array type with its innermost element replaced: `Item[][]` with `long` is `long[][]`.
  fileprivate func replacingArrayElement(with element: JavaType) -> JavaType {
    if case .array(let inner) = self {
      return .array(inner.replacingArrayElement(with: element))
    }
    return element
  }

  /// This type without generic arguments, as `T[]::new` needs: `Box<Long>[]` is `Box[]`.
  fileprivate var erasingTypeArguments: JavaType {
    switch self {
    case .array(let inner):
      .array(inner.erasingTypeArguments)
    case .class(let package, let name, _):
      .class(package: package, name: name)
    default:
      self
    }
  }
}

/// Names the parameters of the Java lambdas a conversion introduces. Nested conversions share one
/// instance, so each lambda gets its own name: Java rejects a lambda parameter that shadows an
/// enclosing one. The `$` keeps them apart from the method's parameters, whose names come from
/// Swift identifiers and can't contain it.
final class JavaLambdaParameterNames {
  private var count = 0

  /// `row$0`, then `row$1`, ...
  func next(_ base: String) -> String {
    defer { count += 1 }
    return "\(base)$\(count)"
  }
}
