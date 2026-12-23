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

extension JNISwift2JavaGenerator {

  struct NativeJavaTranslation {
    let config: Configuration
    let javaPackage: String
    let javaClassLookupTable: JavaClassLookupTable
    var knownTypes: SwiftKnownTypes
    let protocolWrappers: [ExtractedNominalType: JavaInterfaceSwiftWrapper]
    let logger: Logger

    /// Translates a Swift function into the native JNI method signature.
    func translate(
      functionSignature: SwiftFunctionSignature,
      translatedFunctionSignature: TranslatedFunctionSignature,
      methodName: String,
      parentName: SwiftQualifiedTypeName
    ) throws -> NativeFunctionSignature {
      let parameters = try zip(translatedFunctionSignature.parameters, functionSignature.parameters).map {
        translatedParameter,
        swiftParameter in
        let parameterName = translatedParameter.parameter.name
        return try translateParameter(
          type: swiftParameter.type,
          parameterName: parameterName,
          methodName: methodName,
          parentName: parentName,
          genericParameters: functionSignature.genericParameters,
          genericRequirements: functionSignature.genericRequirements
        )
      }

      // Lower the self parameter.
      let selfIsExtractedProtocolRequirement = self.extractedProtocol(for: functionSignature.selfParameter?.selfType) != nil

      let nativeSelf: NativeParameter? =
        switch functionSignature.selfParameter {
        case .instance(_, let swiftType):
          if let protocolType = self.extractedProtocol(for: swiftType) {
            // 'self' of a protocol requirement is reconstructed by opening
            // the existential from (selfPointer, selfTypePointer).
            NativeParameter(
              parameters: [
                JavaParameter(name: "selfPointer", type: .long)
              ],
              conversion: .extractSwiftProtocolValue(
                .constant("selfPointer"),
                typeMetadataVariableName: .constant("selfTypePointer"),
                protocolTypes: [protocolType]
              ),
              indirectConversion: nil,
              conversionCheck: nil
            )
          } else {
            try translateParameter(
              type: swiftType,
              parameterName: "selfPointer",
              methodName: methodName,
              parentName: parentName,
              genericParameters: functionSignature.genericParameters,
              genericRequirements: functionSignature.genericRequirements
            )
          }
        case nil, .initializer(_), .staticMethod(_), .classMethod(_):
          nil
        }

      let selfTypeParameter: NativeParameter? =
        if let selfType = functionSignature.selfParameter?.selfType,
          selfType.asNominalTypeDeclaration?.isGeneric == true || selfIsExtractedProtocolRequirement
        {
          try translateParameter(
            type: .metatype(selfType),
            parameterName: "selfTypePointer",
            methodName: methodName,
            parentName: parentName,
            genericParameters: functionSignature.genericParameters,
            genericRequirements: functionSignature.genericRequirements
          )
        } else {
          nil
        }

      let result = try translateResult(swiftType: functionSignature.result.type, methodName: methodName)
      assert(
        translatedFunctionSignature.result.nativeJavaType == result.javaType,
        "Not synchronized with JavaTranslation, \(translatedFunctionSignature.result.nativeJavaType) != \(result.javaType), name=\(methodName)"
      )
      assert(
        translatedFunctionSignature.result.outParameters.map(\.type) == result.outParameters.map(\.type.javaType),
        "Not synchronized with JavaTranslation, \(translatedFunctionSignature.result.outParameters.map(\.type)) != \(result.outParameters.map(\.type.javaType)), name=\(methodName)"
      )

      return NativeFunctionSignature(
        selfParameter: nativeSelf,
        selfTypeParameter: selfTypeParameter,
        parameters: parameters,
        result: result
      )
    }

    func translateParameter(
      type: SwiftType,
      parameterName: String,
      methodName: String,
      parentName: SwiftQualifiedTypeName,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement]
    ) throws -> NativeParameter {
      switch type {
      case .nominal(let nominalType):
        let nominalTypeName = nominalType.nominalTypeDecl.name

        if let knownType = nominalType.asKnownType {
          switch knownType {
          case .optional(let wrapped):
            return try translateOptionalParameter(
              wrappedType: wrapped,
              parameterName: parameterName
            )

          case .array(let element):
            return try translateArrayParameter(elementType: element, parameterName: parameterName)

          case .dictionary(let key, let value):
            return try translateDictionaryParameter(
              keyType: key,
              valueType: value,
              parameterName: parameterName
            )

          case .set(let element):
            return try translateSetParameter(
              elementType: element,
              parameterName: parameterName
            )

          case .unsafeRawBufferPointer, .unsafeMutableRawBufferPointer:
            let isMutable = knownType.kind == .unsafeMutableRawBufferPointer
            return NativeParameter(
              parameters: [
                JavaParameter(name: parameterName, type: .array(.byte))
              ],
              conversion: .jniByteArrayToUnsafeRawBufferPointer(.placeholder, name: parameterName, mutable: isMutable),
              indirectConversion: nil,
              conversionCheck: nil
            )

          case .foundationDate, .essentialsDate, .foundationData, .essentialsData, .foundationURL, .essentialsURL:
            // Handled as wrapped struct
            break

          case .foundationUUID, .essentialsUUID:
            let uuidStringVariable = "\(parameterName)_string$"
            let initUUIDStep = NativeSwiftConversionStep.unwrapOptional(
              .method(
                .constant("UUID"),
                function: "init",
                arguments: [("uuidString", .placeholder)]
              ),
              name: parameterName,
              fatalErrorMessage: "Invalid UUID string passed from Java: \\(\(uuidStringVariable))"
            )

            return NativeParameter(
              parameters: [
                JavaParameter(name: parameterName, type: .javaLangString)
              ],
              conversion: .replacingPlaceholder(
                .aggregate(
                  variable: uuidStringVariable,
                  [initUUIDStep]
                ),
                placeholder: .initFromJNI(.placeholder, swiftType: self.knownTypes.string)
              ),
              indirectConversion: nil,
              conversionCheck: nil
            )

          default:
            guard let javaType = JNIJavaTypeTranslator.translate(knownType: knownType.kind, config: self.config),
              javaType.implementsJavaValue
            else {
              throw JavaTranslationError.unsupportedSwiftType(type)
            }

            let indirectStepType = JNIJavaTypeTranslator.indirectConversionStepSwiftType(
              for: knownType.kind,
              from: knownTypes
            )
            let indirectCheck = JNIJavaTypeTranslator.checkStep(for: knownType.kind, from: knownTypes)

            return NativeParameter(
              parameters: [
                JavaParameter(name: parameterName, type: javaType)
              ],
              conversion: indirectStepType != nil
                ? .labelessAssignmentOfVariable(.placeholder, swiftType: type)
                : .initFromJNI(.placeholder, swiftType: type),
              indirectConversion: indirectStepType.flatMap { .initFromJNI(.placeholder, swiftType: $0) },
              conversionCheck: indirectCheck
            )

          }
        }

        if nominalType.isSwiftJavaWrapper {
          guard let javaType = nominalTypeName.parseJavaClassFromSwiftJavaName(in: self.javaClassLookupTable) else {
            throw JavaTranslationError.wrappedJavaClassTranslationNotProvided(type)
          }

          return NativeParameter(
            parameters: [
              JavaParameter(name: parameterName, type: javaType)
            ],
            conversion: .initializeSwiftJavaWrapper(
              .unwrapOptional(
                .placeholder,
                name: parameterName,
                fatalErrorMessage:
                  "\(parameterName) was null in call to \\(#function), but Swift requires non-optional!"
              ),
              wrapperName: nominalTypeName
            ),
            indirectConversion: nil,
            conversionCheck: nil
          )
        }

        // JExtract classes are passed as the pointer.
        return NativeParameter(
          parameters: [
            JavaParameter(name: parameterName, type: .long)
          ],
          conversion: .pointee(.extractSwiftValue(.placeholder, swiftType: type)),
          indirectConversion: nil,
          conversionCheck: nil
        )

      case .tuple([]):
        return NativeParameter(
          parameters: [
            JavaParameter(name: parameterName, type: .void)
          ],
          conversion: .placeholder,
          indirectConversion: nil,
          conversionCheck: nil
        )

      case .function(let functionType):
        return try translateFunctionParameter(
          swiftType: type,
          functionType: functionType,
          parameterName: parameterName,
          methodName: methodName,
          parentName: parentName
        )

      case .opaque(let proto), .existential(let proto):
        return try translateProtocolParameter(
          protocolType: proto,
          parameterName: parameterName
        )

      case .genericParameter:
        if let concreteTy = type.typeIn(genericParameters: genericParameters, genericRequirements: genericRequirements) {
          return try translateProtocolParameter(
            protocolType: concreteTy,
            parameterName: parameterName
          )
        }

        throw JavaTranslationError.unsupportedSwiftType(type)

      case .metatype:
        return NativeParameter(
          parameters: [
            JavaParameter(name: parameterName, type: .long)
          ],
          conversion: .extractMetatypeValue(.placeholder),
          indirectConversion: nil,
          conversionCheck: nil
        )

      case .tuple(let elements) where elements.count == 1:
        return try translateParameter(
          type: elements[0].type,
          parameterName: parameterName,
          methodName: methodName,
          parentName: parentName,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements
        )

      case .tuple(let elements) where !elements.isEmpty:
        return try translateTupleParameter(
          elements: elements,
          parameterName: parameterName,
          methodName: methodName,
          parentName: parentName,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements
        )

      case .tuple, .composite, .inlineArray:
        throw JavaTranslationError.unsupportedSwiftType(type)
      }
    }

    func translateTupleParameter(
      elements: [SwiftTupleElement],
      parameterName: String,
      methodName: String,
      parentName: SwiftQualifiedTypeName,
      genericParameters: [SwiftGenericParameterDeclaration],
      genericRequirements: [SwiftGenericRequirement]
    ) throws -> NativeParameter {
      var allJNIParameters: [JavaParameter] = []
      var elementConversions: [(label: String?, conversion: NativeSwiftConversionStep)] = []

      for (idx, element) in elements.enumerated() {
        let elementParamName = "\(parameterName)_\(idx)"
        let elementNative = try translateParameter(
          type: element.type,
          parameterName: elementParamName,
          methodName: methodName,
          parentName: parentName,
          genericParameters: genericParameters,
          genericRequirements: genericRequirements
        )
        allJNIParameters.append(contentsOf: elementNative.parameters)
        elementConversions.append((label: element.label, conversion: elementNative.conversion))
      }

      return NativeParameter(
        parameters: allJNIParameters,
        conversion: .tupleConstruct(elements: elementConversions),
        indirectConversion: nil,
        conversionCheck: nil
      )
    }

    func translateFunctionParameter(
      swiftType: SwiftType,
      functionType: SwiftFunctionType,
      parameterName: String,
      methodName: String,
      parentName: SwiftQualifiedTypeName
    ) throws -> NativeParameter {
      // A Java exception thrown by the closure is rethrown in Swift as a `Throwable`,
      // which can't satisfy a typed `throws(E)` clause.
      if functionType.isTypedThrowing {
        throw JavaTranslationError.unsupportedSwiftType(swiftType)
      }

      // @Sendable is not supported yet as "environment" is later captured inside the closure.
      if functionType.isEscaping {
        // For escaping closures we e need to create a Swift wrapper around
        // the passed down Java functional interface because we must keep it
        // alive with a global ref, that will remain around for as long as the
        // escaping closure is.
        //
        // Prepare the name and shapes of the Java side functional interface
        // and Swift side @JavaInterface wrapper we'll use to implement that
        // interface (and keep the Java object reachable).

        // Name it: interface MyClass_myMethod_theClosure { ... }
        let javaClosureInterfaceName = String.flatName(
          prefix: "Java",
          parent: parentName,
          method: methodName,
          parameter: parameterName,
        )
        let javaBinaryName = String.javaBinaryName(
          package: self.javaPackage,
          parent: parentName,
          method: methodName,
          qualifier: parameterName,
        )
        let generator = JavaInterfaceProtocolWrapperGenerator()
        let syntheticFunction = try generator.generateSyntheticClosureFunction(
          functionType: functionType,
          javaInterfaceName: javaClosureInterfaceName,
          javaBinaryName: javaBinaryName,
        )

        return NativeParameter(
          parameters: [
            JavaParameter(
              name: parameterName,
              type: .class(
                package: javaPackage,
                name: String.javaQualifiedName(parentName.fullName, methodName, parameterName)
              )
            )
          ],
          conversion: .escapingClosureLowering(
            syntheticFunction: syntheticFunction
          ),
          indirectConversion: nil,
          conversionCheck: nil,
          syntheticClosure: syntheticFunction
        )
      }

      // Non-escaping closures use the legacy translation
      var parameters = [NativeParameter]()
      for (i, parameter) in functionType.parameters.enumerated() {
        let closureParamName = (parameter.parameterName ?? "_\(i)").javaSafeIdentifier
        let closureParameter = try translateClosureParameter(
          parameter.type,
          parameterName: closureParamName
        )
        parameters.append(closureParameter)
      }

      let result = try translateClosureResult(functionType.resultType)
      // Throwing closures always get a generated interface whose `apply` declares `throws Exception`.
      let interfaceJavaType =
        if !functionType.isThrowing, let known = KnownJavaFunctionalInterface.find(functionType) {
          known.javaType
        } else {
          JavaType.class(
            package: javaPackage,
            name: String.javaQualifiedName(parentName.fullName, methodName, parameterName)
          )
        }

      return NativeParameter(
        parameters: [
          JavaParameter(
            name: parameterName,
            type: interfaceJavaType
          )
        ],
        conversion: .closureLowering(
          parameters: parameters,
          result: result,
          functionType: functionType
        ),
        indirectConversion: nil,
        conversionCheck: nil
      )
    }

    func translateProtocolParameter(
      protocolType: SwiftType,
      parameterName: String
    ) throws -> NativeParameter {
      switch protocolType {
      case .nominal(let nominalType):
        return try translateProtocolParameter(
          protocolTypes: [nominalType],
          parameterName: parameterName
        )

      case .composite(let types):
        let protocolTypes = try types.map {
          guard let nominalTypeName = $0.asNominalType else {
            throw JavaTranslationError.unsupportedSwiftType($0)
          }
          return nominalTypeName
        }

        return try translateProtocolParameter(
          protocolTypes: protocolTypes,
          parameterName: parameterName
        )

      default:
        throw JavaTranslationError.unsupportedSwiftType(protocolType)
      }
    }

    private func translateProtocolParameter(
      protocolTypes: [SwiftNominalType],
      parameterName: String
    ) throws -> NativeParameter {
      // We allow Java implementations if we are able to generate the needed
      // Swift wrappers for all the protocol types.
      let allowsJavaImplementations = protocolTypes.allSatisfy { protocolType in
        self.protocolWrappers.contains(where: { $0.value.protocolType == protocolType })
      }

      return NativeParameter(
        parameters: [
          JavaParameter(name: parameterName, type: .javaLangObject)
        ],
        conversion: .interfaceToSwiftObject(
          .placeholder,
          swiftWrapperClassName: JNISwift2JavaGenerator.protocolParameterBoxClassName(
            protocolTypes: protocolTypes
          ),
          protocolTypes: protocolTypes,
          allowsJavaImplementations: allowsJavaImplementations
        ),
        indirectConversion: nil,
        conversionCheck: nil
      )
    }

    func translateOptionalParameter(
      wrappedType swiftType: SwiftType,
      parameterName: String
    ) throws -> NativeParameter {
      let discriminatorName = "\(parameterName)_discriminator"
      let valueName = "\(parameterName)_value"

      switch swiftType {
      case .nominal(let nominalType):
        let nominalTypeName = nominalType.nominalTypeDecl.name

        if let knownType = nominalType.nominalTypeDecl.knownTypeKind {
          switch knownType {
          case .foundationDate, .essentialsDate:
            // Handled as wrapped struct
            break

          case .foundationData, .essentialsData:
            // Handled as wrapped struct
            break

          case .array:
            guard case .array(let elementType) = nominalType.asKnownType else {
              throw JavaTranslationError.unsupportedSwiftType(swiftType)
            }

            let arrayParameter = try translateArrayParameter(elementType: elementType, parameterName: parameterName)
            guard case .concrete(let arrayJavaType) = arrayParameter.parameters.first?.type else {
              throw JavaTranslationError.unsupportedSwiftType(swiftType)
            }

            return NativeParameter(
              parameters: [
                JavaParameter(name: discriminatorName, type: .byte),
                JavaParameter(name: valueName, type: arrayJavaType),
              ],
              conversion: .optionalLowering(
                arrayParameter.conversion,
                discriminatorName: discriminatorName,
                valueName: valueName
              ),
              indirectConversion: nil,
              conversionCheck: nil
            )

          default:
            guard let javaType = JNIJavaTypeTranslator.translate(knownType: knownType, config: self.config),
              javaType.implementsJavaValue
            else {
              self.logger.debug("Known type \(knownType) is not supported for optional parameters, skipping.")
              throw JavaTranslationError.unsupportedSwiftType(swiftType)
            }

            let indirectStepType = JNIJavaTypeTranslator.indirectConversionStepSwiftType(
              for: knownType,
              from: knownTypes
            )
            let indirectCheck = JNIJavaTypeTranslator.checkStep(for: knownType, from: knownTypes)
            let valueConversion: NativeSwiftConversionStep =
              if indirectStepType != nil {
                .labelessAssignmentOfVariable(.constant(parameterName), swiftType: swiftType)
              } else {
                .initFromJNI(.placeholder, swiftType: swiftType)
              }

            return NativeParameter(
              parameters: [
                JavaParameter(name: discriminatorName, type: .byte),
                JavaParameter(name: valueName, type: javaType),
              ],
              conversion: .optionalLowering(
                valueConversion,
                discriminatorName: discriminatorName,
                valueName: valueName
              ),
              indirectConversion: indirectStepType.flatMap { .initFromJNI(.constant(valueName), swiftType: $0) },
              conversionCheck: indirectCheck
            )
          }
        }

        if nominalType.isSwiftJavaWrapper {
          guard let javaType = nominalTypeName.parseJavaClassFromSwiftJavaName(in: self.javaClassLookupTable) else {
            throw JavaTranslationError.wrappedJavaClassTranslationNotProvided(swiftType)
          }

          return NativeParameter(
            parameters: [
              JavaParameter(name: parameterName, type: javaType)
            ],
            conversion: .optionalMap(.initializeSwiftJavaWrapper(.placeholder, wrapperName: nominalTypeName)),
            indirectConversion: nil,
            conversionCheck: nil
          )
        }

        // Assume JExtract wrapped class
        return NativeParameter(
          parameters: [JavaParameter(name: parameterName, type: .long)],
          conversion: .pointee(
            .optionalChain(
              .extractSwiftValue(
                .placeholder,
                swiftType: swiftType,
                allowNil: true
              )
            )
          ),
          indirectConversion: nil,
          conversionCheck: nil
        )

      default:
        throw JavaTranslationError.unsupportedSwiftType(swiftType)
      }
    }

    func translateOptionalResult(
      wrappedType swiftType: SwiftType,
      methodName: String,
      resultName: String = "result"
    ) throws -> NativeResult {
      let discriminatorName = "\(resultName)_discriminator$"

      switch swiftType {
      case .nominal(let nominalType):
        let nominalTypeName = nominalType.nominalTypeDecl.qualifiedName
        if let knownType = nominalType.nominalTypeDecl.knownTypeKind {
          if let javaType = JNIJavaTypeTranslator.translate(knownType: knownType, config: self.config),
            javaType.implementsJavaValue
          {
            // Check if we can fit the value and a discriminator byte in a primitive.
            // so the return JNI value will be (value, discriminator)
            if let nextIntergralTypeWithSpaceForByte = javaType.nextIntergralTypeWithSpaceForByte {
              return NativeResult(
                javaType: nextIntergralTypeWithSpaceForByte.javaType,
                conversion: .getJNIValue(
                  .optionalRaisingWidenIntegerType(
                    .placeholder,
                    resultName: resultName,
                    valueType: javaType,
                    combinedSwiftType: nextIntergralTypeWithSpaceForByte.swiftType,
                    valueSizeInBytes: nextIntergralTypeWithSpaceForByte.valueBytes
                  )
                ),
                outParameters: []
              )
            } else {
              // Use indirect byte array to store discriminator
              let valueConversion: NativeSwiftConversionStep =
                if let indirectReturnType = JNIJavaTypeTranslator.indirectConversionStepSwiftType(
                  for: knownType,
                  from: knownTypes
                ) {
                  .getJNIValue(.labelessInitializer(.placeholder, swiftType: indirectReturnType))
                } else {
                  .getJNIValue(.placeholder)
                }

              return NativeResult(
                javaType: javaType,
                conversion: .optionalRaisingIndirectReturn(
                  valueConversion,
                  resultName: "\(resultName)$",
                  returnType: javaType,
                  discriminatorParameterName: discriminatorName
                ),
                outParameters: [
                  JavaParameter(name: discriminatorName, type: .array(.byte))
                ]
              )
            }
          }
        }

        if nominalType.isSwiftJavaWrapper {
          guard let javaType = nominalTypeName.parseJavaClassFromSwiftJavaName(in: self.javaClassLookupTable) else {
            throw JavaTranslationError.wrappedJavaClassTranslationNotProvided(swiftType)
          }

          return NativeResult(
            javaType: javaType,
            conversion: .getJNIValue(.asOptional(.placeholder)),
            outParameters: []
          )
        }

      case .tuple:
        break

      default:
        throw JavaTranslationError.unsupportedSwiftType(swiftType)
      }

      // Common indirect conversion
      let wrappedValueResult = try translateResult(
        swiftType: swiftType,
        methodName: methodName,
        resultName: resultName + "Wrapped"
      )
      return NativeResult(
        javaType: wrappedValueResult.javaType,
        conversion: .optionalRaisingIndirectReturn(
          wrappedValueResult.conversion,
          resultName: "\(resultName)$",
          returnType: wrappedValueResult.javaType,
          discriminatorParameterName: discriminatorName
        ),
        outParameters: [
          JavaParameter(name: discriminatorName, type: .array(.byte))
        ] + wrappedValueResult.outParameters
      )
    }

    func translateClosureResult(
      _ type: SwiftType
    ) throws -> NativeResult {
      switch type {
      case .nominal(let nominal):
        if let knownType = nominal.nominalTypeDecl.knownTypeKind {

          if knownType == .void {
            return NativeResult(
              javaType: .void,
              conversion: .placeholder,
              outParameters: []
            )
          }

          guard let javaType = JNIJavaTypeTranslator.translate(knownType: knownType, config: self.config),
            javaType.implementsJavaValue
          else {
            throw JavaTranslationError.unsupportedSwiftType(type)
          }

          // Only support primitives for now.
          return NativeResult(
            javaType: javaType,
            conversion: .initFromJNI(.placeholder, swiftType: type),
            outParameters: []
          )
        }

        // Custom types are not supported yet.
        throw JavaTranslationError.unsupportedSwiftType(type)

      case .tuple([]):
        return NativeResult(
          javaType: .void,
          conversion: .placeholder,
          outParameters: []
        )

      case .function, .metatype, .tuple, .existential, .opaque, .genericParameter, .composite, .inlineArray:
        throw JavaTranslationError.unsupportedSwiftType(type)
      }
    }

    func translateClosureParameter(
      _ type: SwiftType,
      parameterName: String
    ) throws -> NativeParameter {
      switch type {
      case .nominal(let nominal):
        if let knownType = nominal.nominalTypeDecl.knownTypeKind {
          guard let javaType = JNIJavaTypeTranslator.translate(knownType: knownType, config: self.config),
            javaType.implementsJavaValue
          else {
            throw JavaTranslationError.unsupportedSwiftType(type)
          }

          // Only support primitives for now.
          return NativeParameter(
            parameters: [
              JavaParameter(name: parameterName, type: javaType)
            ],
            conversion: .getJValue(.placeholder),
            indirectConversion: nil,
            conversionCheck: nil
          )
        }

        // Custom types are not supported yet.
        throw JavaTranslationError.unsupportedSwiftType(type)

      case .function, .metatype, .tuple, .existential, .opaque, .genericParameter, .composite, .inlineArray:
        throw JavaTranslationError.unsupportedSwiftType(type)
      }
    }

    func translateResult(
      swiftType: SwiftType,
      methodName: String,
      resultName: String = "result"
    ) throws -> NativeResult {
      switch swiftType {
      case .nominal(let nominalType):
        let nominalTypeName = nominalType.nominalTypeDecl.qualifiedName
        if let knownType = nominalType.asKnownType {
          switch knownType {
          case .optional(let wrapped):
            return try translateOptionalResult(wrappedType: wrapped, methodName: methodName, resultName: resultName)

          case .array(let elementType):
            return try translateArrayResult(elementType: elementType, resultName: resultName)

          case .dictionary(let keyType, let valueType):
            return try translateDictionaryResult(
              keyType: keyType,
              valueType: valueType,
              resultName: resultName
            )

          case .set(let elementType):
            return try translateSetResult(
              elementType: elementType,
              resultName: resultName
            )

          case .foundationDate, .essentialsDate, .foundationData, .essentialsData, .foundationURL, .essentialsURL:
            // Handled as wrapped struct
            break

          case .foundationUUID, .essentialsUUID:
            return NativeResult(
              javaType: .javaLangString,
              conversion: .getJNIValue(.member(.placeholder, member: "uuidString")),
              outParameters: []
            )

          default:
            guard let javaType = JNIJavaTypeTranslator.translate(knownType: knownType.kind, config: self.config),
              javaType.implementsJavaValue
            else {
              throw JavaTranslationError.unsupportedSwiftType(swiftType)
            }

            if let indirectReturnType = JNIJavaTypeTranslator.indirectConversionStepSwiftType(
              for: knownType.kind,
              from: knownTypes
            ) {
              return NativeResult(
                javaType: javaType,
                conversion: .getJNIValue(.labelessInitializer(.placeholder, swiftType: indirectReturnType)),
                outParameters: []
              )
            } else {
              return NativeResult(
                javaType: javaType,
                conversion: .getJNIValue(.placeholder),
                outParameters: []
              )
            }
          }
        }

        if nominalType.isSwiftJavaWrapper {
          guard let javaType = nominalTypeName.parseJavaClassFromSwiftJavaName(in: self.javaClassLookupTable) else {
            throw JavaTranslationError.wrappedJavaClassTranslationNotProvided(swiftType)
          }
          return NativeResult(
            javaType: javaType,
            conversion: .getJNIValue(.asOptional(.placeholder)),
            outParameters: []
          )
        }

        if nominalType.nominalTypeDecl.isGeneric {
          return NativeResult(
            javaType: .void,
            conversion: .genericValueIndirectReturn(
              .getJNIValue(.allocateSwiftValue(.placeholder, name: resultName, swiftType: swiftType)),
              swiftFunctionResultType: swiftType,
              outArgumentName: resultName + "Out"
            ),
            outParameters: [.init(name: resultName + "Out", type: ._OutSwiftGenericInstance)]
          )
        } else {
          return NativeResult(
            javaType: .long,
            conversion: .getJNIValue(.allocateSwiftValue(.placeholder, name: resultName, swiftType: swiftType)),
            outParameters: []
          )
        }

      case .tuple([]):
        return NativeResult(
          javaType: .void,
          conversion: .placeholder,
          outParameters: []
        )

      case .tuple(let elements) where elements.count == 1:
        return try translateResult(swiftType: elements[0].type, methodName: methodName, resultName: resultName)

      case .tuple(let elements) where !elements.isEmpty:
        return try translateTupleResult(methodName: methodName, elements: elements, resultName: resultName)

      case .opaque(let proto), .existential(let proto):
        guard case .nominal(let protoNominalType) = proto, protoNominalType.isProtocol else {
          throw JavaTranslationError.cannotReturnNonExtractedProtocol(proto)
        }

        return translateProtocolResult(
          protocolType: SwiftNominalType(nominalTypeDecl: protoNominalType.nominalTypeDecl),
          resultName: resultName
        )

      case .metatype, .tuple, .function, .genericParameter, .composite, .inlineArray:
        throw JavaTranslationError.unsupportedSwiftType(swiftType)
      }
    }

    /// Boxes a returned `any P` / `some P` value.
    private func translateProtocolResult(
      protocolType: SwiftNominalType,
      resultName: String
    ) -> NativeResult {
      NativeResult(
        javaType: .void,
        conversion: .existentialValueIndirectReturn(
          .allocateExistentialValue(.placeholder, name: resultName, protocolTypes: [protocolType]),
          outArgumentName: resultName + "Out"
        ),
        outParameters: [.init(name: resultName + "Out", type: ._OutSwiftGenericInstance)]
      )
    }

    func translateTupleResult(
      methodName: String,
      elements: [SwiftTupleElement],
      resultName: String
    ) throws -> NativeResult {
      var outParameters: [JavaParameter] = []
      var destructureElements: [(index: Int, label: String?, conversion: NativeSwiftConversionStep, outParamName: String, javaType: JavaType)] = []

      for (idx, element) in elements.enumerated() {
        let outParamName = "\(resultName)_\(idx)$"

        // Get the JNI type for this element
        let elementResult = try translateResult(
          swiftType: element.type,
          methodName: methodName,
          resultName: outParamName
        )

        outParameters.append(contentsOf: elementResult.outParameters)
        if !elementResult.javaType.isVoid {
          // Convert direct result to indirect result
          outParameters.append(
            JavaParameter(name: outParamName, type: .array(elementResult.javaType))
          )
        }

        destructureElements.append(
          (
            index: idx,
            label: element.label,
            conversion: elementResult.conversion,
            outParamName: outParamName,
            javaType: elementResult.javaType
          )
        )
      }

      return NativeResult(
        javaType: .void,
        conversion: .tupleDestructure(elements: destructureElements),
        outParameters: outParameters
      )
    }

    func translateArrayResult(
      elementType: SwiftType,
      resultName: String
    ) throws -> NativeResult {
      switch elementType {
      case .nominal(let nominalType) where nominalType.nominalTypeDecl.knownTypeKind == .array:
        guard let fullKnownType = nominalType.asKnownType else {
          throw JavaTranslationError.unsupportedSwiftType(known: .array(elementType))
        }

        guard case .array(let innerElement) = fullKnownType else {
          throw JavaTranslationError.unsupportedSwiftType(known: .array(elementType))
        }

        if let (leaf, depth) = arrayLeafType(of: knownTypes.arraySugar(elementType)) {
          // Rows of wrapped values cross as `long[][]`: allocate each value and pass its pointer.
          return NativeResult(
            javaType: .array(nestedJavaArray(of: .long, depth: depth - 1)),
            conversion: .getJNIValue(allocatingValues(.placeholder, depth: depth, swiftType: leaf)),
            outParameters: []
          )
        }

        let innerResult = try translateArrayResult(elementType: innerElement, resultName: resultName)
        return NativeResult(
          javaType: .array(innerResult.javaType),
          conversion: .getJNIValue(.placeholder),
          outParameters: []
        )

      case .nominal(let nominalType):
        let nominalTypeName = nominalType.nominalTypeDecl.qualifiedName
        if let knownType = nominalType.nominalTypeDecl.knownTypeKind {
          guard let javaType = JNIJavaTypeTranslator.translate(knownType: knownType, config: self.config),
            javaType.implementsJavaValue
          else {
            throw JavaTranslationError.unsupportedSwiftType(known: .array(elementType))
          }

          return NativeResult(
            javaType: .array(javaType),
            conversion: .getJNIValue(.placeholder),
            outParameters: []
          )
        }

        if nominalType.isSwiftJavaWrapper {
          guard let javaType = nominalTypeName.parseJavaClassFromSwiftJavaName(in: self.javaClassLookupTable) else {
            throw JavaTranslationError.wrappedJavaClassTranslationNotProvided(elementType)
          }

          return NativeResult(
            javaType: .array(javaType),
            conversion: .getJNIValue(.asOptional(.placeholder)),
            outParameters: []
          )
        }

        // Assume JExtract imported class
        return NativeResult(
          javaType: .array(.long),
          conversion:
            .getJNIValue(
              .method(
                .placeholder,
                function: "map",
                arguments: [
                  (
                    nil,
                    .closure(
                      args: ["object$"],
                      body: .allocateSwiftValue(.constant("object$"), name: "object$", swiftType: elementType)
                    )
                  )
                ]
              )
            ),
          outParameters: []
        )

      default:
        throw JavaTranslationError.unsupportedSwiftType(known: .array(elementType))
      }
    }

    func translateArrayParameter(
      elementType: SwiftType,
      parameterName: String
    ) throws -> NativeParameter {
      switch elementType {
      case .nominal(let nominalType) where nominalType.nominalTypeDecl.knownTypeKind == .array:
        guard let fullKnownType = nominalType.asKnownType else {
          throw JavaTranslationError.unsupportedSwiftType(elementType)
        }

        guard case .array(let innerElement) = fullKnownType else {
          throw JavaTranslationError.unsupportedSwiftType(elementType)
        }

        if let (leaf, depth) = arrayLeafType(of: knownTypes.arraySugar(elementType)) {
          // Rows of wrapped values cross as `long[][]`: decode the pointers, then read each value.
          return NativeParameter(
            parameters: [
              JavaParameter(name: parameterName, type: .array(nestedJavaArray(of: .long, depth: depth - 1)))
            ],
            conversion: readingPointers(
              .initFromJNI(.placeholder, swiftType: nestedSwiftArray(of: knownTypes.int64, depth: depth)),
              depth: depth,
              swiftType: leaf
            ),
            indirectConversion: nil,
            conversionCheck: nil
          )
        }

        let innerParam = try translateArrayParameter(elementType: innerElement, parameterName: parameterName)
        guard case .concrete(let innerJavaType) = innerParam.parameters.first?.type else {
          throw JavaTranslationError.unsupportedSwiftType(elementType)
        }
        return NativeParameter(
          parameters: [
            JavaParameter(name: parameterName, type: .array(innerJavaType))
          ],
          conversion: .initFromJNI(.placeholder, swiftType: knownTypes.arraySugar(elementType)),
          indirectConversion: nil,
          conversionCheck: nil
        )

      case .nominal(let nominalType):
        if let knownType = nominalType.nominalTypeDecl.knownTypeKind {
          guard let javaType = JNIJavaTypeTranslator.translate(knownType: knownType, config: self.config),
            javaType.implementsJavaValue
          else {
            throw JavaTranslationError.unsupportedSwiftType(elementType)
          }

          return NativeParameter(
            parameters: [
              JavaParameter(name: parameterName, type: .array(javaType))
            ],
            conversion: .initFromJNI(.placeholder, swiftType: knownTypes.arraySugar(elementType)),
            indirectConversion: nil,
            conversionCheck: nil
          )
        }

        guard !nominalType.isSwiftJavaWrapper else {
          throw JavaTranslationError.unsupportedSwiftType(knownTypes.arraySugar(elementType))
        }

        // Assume JExtract wrapped class
        return NativeParameter(
          parameters: [JavaParameter(name: parameterName, type: .array(.long))],
          conversion: .method(
            .initFromJNI(.placeholder, swiftType: knownTypes.arraySugar(self.knownTypes.int64)),
            function: "map",
            arguments: [
              (
                nil,
                .closure(
                  args: ["pointer$"],
                  body: .pointee(
                    .extractSwiftValue(
                      .constant("pointer$"),
                      swiftType: elementType,
                      allowNil: false,
                      convertLongFromJNI: false
                    )
                  )
                )
              )
            ]
          ),
          indirectConversion: nil,
          conversionCheck: nil
        )

      default:
        throw JavaTranslationError.unsupportedSwiftType(elementType)
      }
    }

    /// The element type and nesting depth of an array whose innermost elements are wrapped Swift types:
    /// `[[T]]` is `(T, 2)`. `nil` for other arrays, which convert through `JavaValue`.
    func arrayLeafType(of swiftType: SwiftType) -> (SwiftType, Int)? {
      guard case .nominal(let nominalType) = swiftType else { return nil }
      if case .array(let element) = nominalType.asKnownType {
        return arrayLeafType(of: element).map { ($0.0, $0.1 + 1) }
      }
      guard nominalType.nominalTypeDecl.knownTypeKind == nil, !nominalType.isSwiftJavaWrapper,
        !nominalType.isProtocol
      else {
        return nil
      }
      return (swiftType, 0)
    }

    func nestedSwiftArray(of element: SwiftType, depth: Int) -> SwiftType {
      depth == 0 ? element : knownTypes.arraySugar(nestedSwiftArray(of: element, depth: depth - 1))
    }

    func nestedJavaArray(of element: JavaType, depth: Int) -> JavaType {
      depth == 0 ? element : .array(nestedJavaArray(of: element, depth: depth - 1))
    }

    /// `pointers.map { $0.map { pointer in pointer.pointee } }`, `depth` levels deep.
    func readingPointers(
      _ pointers: NativeSwiftConversionStep,
      depth: Int,
      swiftType: SwiftType
    )
      -> NativeSwiftConversionStep
    {
      let argument = "pointer\(depth)$"
      let body: NativeSwiftConversionStep =
        depth == 1
        ? .pointee(
          .extractSwiftValue(.constant(argument), swiftType: swiftType, allowNil: false, convertLongFromJNI: false)
        )
        : readingPointers(.constant(argument), depth: depth - 1, swiftType: swiftType)
      return .method(pointers, function: "map", arguments: [(nil, .closure(args: [argument], body: body))])
    }

    /// `values.map { $0.map { value in <allocate value> } }`, `depth` levels deep.
    func allocatingValues(
      _ values: NativeSwiftConversionStep,
      depth: Int,
      swiftType: SwiftType
    )
      -> NativeSwiftConversionStep
    {
      let argument = "object\(depth)$"
      let body: NativeSwiftConversionStep =
        depth == 1
        ? .allocateSwiftValue(.constant(argument), name: argument, swiftType: swiftType)
        : allocatingValues(.constant(argument), depth: depth - 1, swiftType: swiftType)
      return .method(values, function: "map", arguments: [(nil, .closure(args: [argument], body: body))])
    }

    func translateDictionaryParameter(
      keyType: SwiftType,
      valueType: SwiftType,
      parameterName: String
    ) throws -> NativeParameter {
      let swiftDictionaryType = knownTypes.dictionarySugar(keyType, valueType)
      let keyBridgeType = try bridgeTypeName(for: keyType)
      let valueBridgeType = try bridgeTypeName(for: valueType)
      return NativeParameter(
        parameters: [
          JavaParameter(name: parameterName, type: .long)
        ],
        conversion: .constructor(
          swiftDictionaryType,
          arguments: [
            ("fromJNI", .placeholder),
            ("in", .constant("environment")),
            ("keyBridge", .constant("\(keyBridgeType).self")),
            ("valueBridge", .constant("\(valueBridgeType).self")),
          ]
        ),
        indirectConversion: nil,
        conversionCheck: nil
      )
    }

    func translateDictionaryResult(
      keyType: SwiftType,
      valueType: SwiftType,
      resultName: String
    ) throws -> NativeResult {
      let keyBridgeType = try bridgeTypeName(for: keyType)
      let valueBridgeType = try bridgeTypeName(for: valueType)
      return NativeResult(
        javaType: .long,
        conversion: .method(
          .placeholder,
          function: "dictionaryGetJNIValue",
          arguments: [
            ("in", .constant("environment")),
            ("keyBridge", .constant("\(keyBridgeType).self")),
            ("valueBridge", .constant("\(valueBridgeType).self")),
          ]
        ),
        outParameters: []
      )
    }

    func translateSetParameter(
      elementType: SwiftType,
      parameterName: String
    ) throws -> NativeParameter {
      let swiftSetType = knownTypes.set(elementType)
      let elementBridgeType = try bridgeTypeName(for: elementType)
      return NativeParameter(
        parameters: [
          JavaParameter(name: parameterName, type: .long)
        ],
        conversion: .constructor(
          swiftSetType,
          arguments: [
            ("fromJNI", .placeholder),
            ("in", .constant("environment")),
            ("elementBridge", .constant("\(elementBridgeType).self")),
          ]
        ),
        indirectConversion: nil,
        conversionCheck: nil
      )
    }

    func translateSetResult(
      elementType: SwiftType,
      resultName: String
    ) throws -> NativeResult {
      let elementBridgeType = try bridgeTypeName(for: elementType)
      return NativeResult(
        javaType: .long,
        conversion: .method(
          .placeholder,
          function: "setGetJNIValue",
          arguments: [
            ("in", .constant("environment")),
            ("elementBridge", .constant("\(elementBridgeType).self")),
          ]
        ),
        outParameters: []
      )
    }

    private func bridgeTypeName(for swiftType: SwiftType) throws -> String {
      switch swiftType {
      case .nominal(let nominalType):
        if let knownType = nominalType.asKnownType {
          switch knownType {
          case .optional(let wrapped):
            return "OptionalBridge<\(try bridgeTypeName(for: wrapped))>"
          case .array(let element):
            return "ArrayBridge<\(try bridgeTypeName(for: element))>"
          case .dictionary(let key, let value):
            return "DictionaryBridge<\(try bridgeTypeName(for: key)), \(try bridgeTypeName(for: value))>"
          case .set(let element):
            return "SetBridge<\(try bridgeTypeName(for: element))>"
          case .bool, .int, .uint, .int8, .uint8, .int16, .uint16, .int32, .uint32, .int64, .uint64, .float, .double, .string:
            return "JavaBoxableBridge<\(swiftType)>"
          default:
            throw JavaTranslationError.unsupportedSwiftType(swiftType)
          }
        }

        if nominalType.isSwiftJavaWrapper {
          return "JavaObjectBridge<\(swiftType)>"
        }

        let bridgeName = JNICaching.bridgeName(for: nominalType)
        if nominalType.genericArguments.isEmpty {
          return bridgeName
        } else {
          return "\(bridgeName)<\(nominalType.genericArguments.map(\.description).joined(separator: .comma))>"
        }

      case .genericParameter:
        throw JavaTranslationError.unsupportedSwiftType(swiftType)

      default:
        throw JavaTranslationError.unsupportedSwiftType(swiftType)
      }
    }

    private func extractedProtocol(for type: SwiftType?) -> SwiftNominalType? {
      guard case .nominal(let nominalType) = type, nominalType.isProtocol else {
        return nil
      }
      return nominalType
    }
  }

  /// Swift 6 treats a collection unpacked into a task-local binding as task-isolated.
  /// Project the owned snapshot at the call site so Swift can select the isolation domain.
  /// Other values, including siblings in a tuple, still undergo the usual isolation checks.
  struct AsyncArgument {
    let name: String
    let capture: String
    let binding: String
    let expression: String

    init(name: String, type: SwiftType) {
      self.name = name
      var projectsCollection = false
      var usesLocal = false

      func argument(_ type: SwiftType, path: String) -> String {
        if case .tuple(let elements) = type {
          // A parenthesized type has no tuple element to project.
          if elements.count == 1, let element = elements.first {
            return argument(element.type, path: path)
          }
          let parts = elements.enumerated().map { index, element in
            let label = element.label.map { "\($0): " } ?? ""
            return label + argument(element.type, path: "\(path).\(index)")
          }
          return "(\(parts.joined(separator: .comma)))"
        }
        switch type.asNominalType?.asKnownType {
        case .array, .dictionary, .set:
          projectsCollection = true
          return "task$inputs.\(path)"
        case .optional(let wrapped):
          return argument(wrapped, path: path)
        default:
          usesLocal = true
          return path
        }
      }

      let projected = argument(type, path: name)
      capture = projectsCollection ? "\(name): \(name)" : name
      binding = projectsCollection && !usesLocal ? "_" : name
      expression = projectsCollection ? projected : name
    }
  }

  struct NativeFunctionSignature {
    // Keep the receiver distinct from a Swift parameter named selfPointer.
    var asyncReceiverName: String? { selfParameter == nil ? nil : "selfPointer$receiver" }

    var asyncArguments: [AsyncArgument] = []
    let selfParameter: NativeParameter?
    var selfTypeParameter: NativeParameter?
    var parameters: [NativeParameter]
    var result: NativeResult
  }

  struct NativeParameter {
    /// One Swift parameter can be lowered to multiple parameters.
    /// E.g. 'Optional<Int>' as (descriptor, value) pair.
    var parameters: [JavaParameter]

    /// Represents how to convert the JNI parameter to a Swift parameter
    let conversion: NativeSwiftConversionStep

    /// Represents swift type for conversion checks. This will introduce a new name$indirect variable used in required checks.
    /// e.g Int64 for Int overflow check on 32-bit platforms
    let indirectConversion: NativeSwiftConversionStep?

    /// Represents check operations executed in if/guard conditional block for check during conversion
    let conversionCheck: NativeSwiftConversionCheck?

    /// Non-nil when this parameter is an `@escaping` closure. Carries the
    /// spec needed to emit the matching `@JavaInterface` Swift wrapper
    /// struct alongside the cdecl thunk. Threaded upward into
    /// ``TranslatedFunctionType/syntheticClosure`` by the Java-translation
    /// pass in ``JavaTranslation/translate(_:)``.
    var syntheticClosure: SyntheticEscapingClosureFunctionType? = nil
  }

  struct NativeResult {
    var javaType: JavaType
    var conversion: NativeSwiftConversionStep

    /// Out parameters for populating the indirect return values.
    var outParameters: [JavaParameter]

    init(javaType: JavaType, conversion: NativeSwiftConversionStep, outParameters: [JavaParameter]) {
      self.javaType = javaType
      self.conversion = conversion.localRefOutermostJNIValue()
      self.outParameters = outParameters
    }
  }

  /// Describes how to convert values between Java types and Swift through JNI
  enum NativeSwiftConversionStep {
    /// The value being converted
    case placeholder

    case constant(String)

    /// `input_component`
    case combinedName(component: String)

    /// `value.getJNIValue(in:)`
    indirect case getJNIValue(NativeSwiftConversionStep)

    /// `value.getJNILocalRefValue(in:)` — used only in return positions of
    /// @_cdecl functions to ensure the local ref survives ARC destruction.
    indirect case getJNILocalRefValue(NativeSwiftConversionStep)

    /// `value.getJValue(in:)`
    indirect case getJValue(NativeSwiftConversionStep)

    /// `SwiftType(from: value, in: environment)`
    indirect case initFromJNI(NativeSwiftConversionStep, swiftType: SwiftType)

    indirect case interfaceToSwiftObject(
      NativeSwiftConversionStep,
      swiftWrapperClassName: String,
      protocolTypes: [SwiftNominalType],
      allowsJavaImplementations: Bool
    )

    indirect case extractSwiftProtocolValue(
      NativeSwiftConversionStep,
      typeMetadataVariableName: NativeSwiftConversionStep,
      protocolTypes: [SwiftNominalType]
    )

    /// Extracts a swift type at a pointer given by a long.
    indirect case extractSwiftValue(
      NativeSwiftConversionStep,
      swiftType: SwiftType,
      allowNil: Bool = false,
      convertLongFromJNI: Bool = true
    )

    indirect case extractMetatypeValue(NativeSwiftConversionStep)

    /// Allocate memory for a Swift value and outputs the pointer
    indirect case allocateSwiftValue(NativeSwiftConversionStep, name: String, swiftType: SwiftType)

    indirect case allocateExistentialValue(NativeSwiftConversionStep, name: String, protocolTypes: [SwiftNominalType])

    /// The thing to which the pointer typed, which is the `pointee` property
    /// of the `Unsafe(Mutable)Pointer` types in Swift.
    indirect case pointee(NativeSwiftConversionStep)

    /// Direct JNI upcall. A throwing callback rethrows Java exceptions as Swift errors.
    indirect case closureLowering(parameters: [NativeParameter], result: NativeResult, functionType: SwiftFunctionType)

    /// Escaping closure lowering using the protocol infrastructure.
    /// This uses UpcallConversionStep for full support of optionals, arrays, custom types, etc.
    /// The closure parameter's user-facing name is supplied by `render(_:_:)`
    /// via the `placeholder` argument; the renderer derives its local
    /// variable names (`javaInterface_<name>$`) from that, so no separate
    /// name payload is needed on the case.
    indirect case escapingClosureLowering(
      syntheticFunction: SyntheticEscapingClosureFunctionType
    )

    indirect case initializeSwiftJavaWrapper(NativeSwiftConversionStep, wrapperName: String)

    indirect case optionalLowering(NativeSwiftConversionStep, discriminatorName: String, valueName: String)

    indirect case optionalChain(NativeSwiftConversionStep)

    indirect case optionalRaisingWidenIntegerType(
      NativeSwiftConversionStep,
      resultName: String,
      valueType: JavaType,
      combinedSwiftType: SwiftKnownTypeDeclKind,
      valueSizeInBytes: Int
    )

    indirect case optionalRaisingIndirectReturn(
      NativeSwiftConversionStep,
      resultName: String,
      returnType: JavaType,
      discriminatorParameterName: String
    )

    indirect case genericValueIndirectReturn(
      NativeSwiftConversionStep,
      swiftFunctionResultType: SwiftType,
      outArgumentName: String
    )

    indirect case existentialValueIndirectReturn(
      NativeSwiftConversionStep,
      outArgumentName: String
    )

    indirect case constructor(
      _ swiftType: SwiftType,
      arguments: [(String?, NativeSwiftConversionStep)] = []
    )

    indirect case method(
      NativeSwiftConversionStep,
      function: String,
      arguments: [(String?, NativeSwiftConversionStep)] = []
    )

    indirect case member(NativeSwiftConversionStep, member: String)

    indirect case optionalMap(NativeSwiftConversionStep)

    indirect case asOptional(NativeSwiftConversionStep)

    indirect case unwrapOptional(NativeSwiftConversionStep, name: String, fatalErrorMessage: String)

    indirect case asyncCompleteFuture(
      swiftFunctionResultType: SwiftType,
      nativeFunctionSignature: NativeFunctionSignature,
      isThrowing: Bool,
      mode: JExtractAsyncFuncMode
    )

    /// `{ (args) -> return body }`
    indirect case closure(args: [String] = [], body: NativeSwiftConversionStep)

    indirect case labelessAssignmentOfVariable(NativeSwiftConversionStep, swiftType: SwiftType)

    indirect case aggregate(variable: String, [NativeSwiftConversionStep])

    indirect case replacingPlaceholder(NativeSwiftConversionStep, placeholder: NativeSwiftConversionStep)

    /// `SwiftType(inner)`
    indirect case labelessInitializer(NativeSwiftConversionStep, swiftType: SwiftType)

    /// Converts a jbyteArray to UnsafeRawBufferPointer or UnsafeMutableRawBufferPointer via GetByteArrayElements
    indirect case jniByteArrayToUnsafeRawBufferPointer(NativeSwiftConversionStep, name: String, mutable: Bool)

    /// Constructs a Swift tuple from individually-converted elements.
    /// E.g. `(label0: conv0, conv1)` for `(label0: Int, String)`
    indirect case tupleConstruct(elements: [(label: String?, conversion: NativeSwiftConversionStep)])

    /// Destructures a Swift tuple result and writes each element to an out-parameter.
    indirect case tupleDestructure(elements: [(index: Int, label: String?, conversion: NativeSwiftConversionStep, outParamName: String, javaType: JavaType)])

    /// Promotes the outermost `.getJNIValue` to `.getJNILocalRefValue`.
    /// Used for `@_cdecl` return positions to ensure the local ref survives
    /// ARC destruction of temporary `JavaObject`s.
    func localRefOutermostJNIValue() -> NativeSwiftConversionStep {
      switch self {
      case .getJNIValue(let inner):
        return .getJNILocalRefValue(inner)
      default:
        return self
      }
    }

    /// Returns the conversion string applied to the placeholder.
    func render(_ printer: inout SwiftPrinter, _ placeholder: String, asyncArgument: Bool = false) -> String {
      // Outside the Swift call even a closure nested in a tuple needs its own type context.
      func bindCallback(_ expression: String, type: SwiftFunctionType) -> String {
        guard asyncArgument else { return expression }
        var localType = type
        localType.isEscaping = false
        let name = "\(placeholder)$callback"
        printer.print("let \(name): \(localType) = \(expression)")
        return name
      }

      // NOTE: 'printer' is used if the conversion wants to cause side-effects.
      // E.g. storing a temporary values into a variable.
      switch self {
      case .placeholder:
        return placeholder

      case .constant(let value):
        return value

      case .combinedName(let component):
        return "\(placeholder)_\(component)"

      case .getJNIValue(let inner):
        let inner = inner.render(&printer, placeholder)
        return "\(inner).getJNIValue(in: environment)"

      case .getJNILocalRefValue(let inner):
        let inner = inner.render(&printer, placeholder)
        return "\(inner).getJNILocalRefValue(in: environment)"

      case .getJValue(let inner):
        let inner = inner.render(&printer, placeholder)
        return "\(inner).getJValue(in: environment)"

      case .initFromJNI(let inner, let swiftType):
        let inner = inner.render(&printer, placeholder)
        return "\(swiftType)(fromJNI: \(inner), in: environment)"

      case .interfaceToSwiftObject(
        let inner,
        let swiftWrapperClassName,
        let protocolTypes,
        let allowsJavaImplementations
      ):
        let inner = inner.render(&printer, placeholder)
        let variableName = "\(inner)swiftObject$"
        let existentialType = SwiftKitPrinting.renderExistentialType(protocolTypes)
        printer.print("let \(variableName): \(existentialType)")

        func printStandardJExtractBlock(_ printer: inout SwiftPrinter) {
          let pointerVariableName = "\(inner)pointer$"
          let typeMetadataVariableName = "\(inner)typeMetadata$"
          printer.print(
            """
            let \(pointerVariableName) = environment.swiftInterface.CallLongMethodA(environment, \(inner), _JNIMethodIDCache.JNISwiftInstance.memoryAddress, [])
            let \(typeMetadataVariableName) = environment.swiftInterface.CallLongMethodA(environment, \(inner), _JNIMethodIDCache.JNISwiftInstance.typeMetadataAddress, [])
            """
          )
          let existentialName = NativeSwiftConversionStep.extractSwiftProtocolValue(
            .constant(pointerVariableName),
            typeMetadataVariableName: .constant(typeMetadataVariableName),
            protocolTypes: protocolTypes
          ).render(&printer, placeholder)

          printer.print("\(variableName) = \(existentialName)")
        }

        // If this protocol type supports being implemented by the user
        // then we will check whether it is a JNI SwiftInstance type
        // or if its a custom class implementing the interface.
        if allowsJavaImplementations {
          printer.printBraceBlock(
            "if environment.swiftInterface.IsInstanceOf(environment, \(inner), _JNIMethodIDCache.JNISwiftInstance.class) != 0"
          ) { printer in
            printStandardJExtractBlock(&printer)
          }
          printer.printBraceBlock("else") { printer in
            let arguments = protocolTypes.map { protocolType in
              let nominalTypeDecl = protocolType.nominalTypeDecl
              return
                "\(nominalTypeDecl.javaInterfaceVariableName): \(nominalTypeDecl.javaInterfaceName)(javaThis: \(inner)!, environment: environment)"
            }
            printer.print("\(variableName) = \(swiftWrapperClassName)(\(arguments.joined(separator: .comma)))")
          }
        } else {
          printStandardJExtractBlock(&printer)
        }

        return variableName

      case .extractSwiftProtocolValue(let inner, let typeMetadataVariableName, let protocolTypes):
        let inner = inner.render(&printer, placeholder)
        let typeMetadataVariableName = typeMetadataVariableName.render(&printer, placeholder)
        let existentialName = "\(inner)Existential$"

        let existentialType = SwiftKitPrinting.renderExistentialType(protocolTypes)

        // TODO: Remove the _openExistential when we decide to only support language mode v6+
        printer.print(
          """
          guard let \(inner)TypeMetadataPointer$ = UnsafeRawPointer(bitPattern: Int(Int64(fromJNI: \(typeMetadataVariableName), in: environment))) else {
            fatalError("\(typeMetadataVariableName) memory address was null")
          }
          let \(inner)DynamicType$: Any.Type = unsafeBitCast(\(inner)TypeMetadataPointer$, to: Any.Type.self)
          guard let \(inner)RawPointer$ = UnsafeMutableRawPointer(bitPattern: Int(Int64(fromJNI: \(inner), in: environment))) else {
            fatalError("\(inner) memory address was null")
          }
          #if hasFeature(ImplicitOpenExistentials)
          let \(existentialName) = \(inner)RawPointer$.load(as: \(inner)DynamicType$) as! \(existentialType)
          #else
          func \(inner)DoLoad<Ty>(_ ty: Ty.Type) -> \(existentialType) {
            \(inner)RawPointer$.load(as: ty) as! \(existentialType)
          }
          let \(existentialName) = _openExistential(\(inner)DynamicType$, do: \(inner)DoLoad)
          #endif
          """
        )
        return existentialName

      case .extractSwiftValue(let inner, let swiftType, let allowNil, let convertLongFromJNI):
        let inner = inner.render(&printer, placeholder)
        let pointerName = "\(inner)$"
        if !allowNil {
          printer.print(#"assert(\#(inner) != 0, "\#(inner) memory address was null")"#)
        }
        if convertLongFromJNI {
          printer.print("let \(inner)Bits$ = Int(Int64(fromJNI: \(inner), in: environment))")
        } else {
          printer.print("let \(inner)Bits$ = Int(\(inner))")
        }
        printer.print("let \(pointerName) = UnsafeMutablePointer<\(swiftType)>(bitPattern: \(inner)Bits$)")
        if !allowNil {
          printer.print(
            """
            guard let \(pointerName) else {
              fatalError("\(inner) memory address was null in call to \\(#function)!")
            }
            """
          )
        }
        return pointerName

      case .extractMetatypeValue(let inner):
        let inner = inner.render(&printer, placeholder)
        let pointerName = "\(inner)$"
        printer.print(
          """
          let \(inner)Bits$ = Int(Int64(fromJNI: \(inner), in: environment))
          guard let \(pointerName) = UnsafeRawPointer(bitPattern: \(inner)Bits$) else {
            fatalError("\(inner) metadata address was null")
          }
          """
        )
        return "unsafeBitCast(\(pointerName), to: Any.Type.self)"

      case .allocateSwiftValue(let inner, let name, let swiftType):
        let inner = inner.render(&printer, placeholder)
        let valueName = "\(name)$value"
        let pointerName = "\(name)$"
        let bitsName = "\(name)Bits$"
        // Evaluate before allocating so a throw cannot leak storage.
        // Keep the result type explicit for overload resolution.
        printer.print(
          """
          let \(valueName): \(swiftType) = \(inner)
          let \(pointerName) = UnsafeMutablePointer<\(swiftType)>.allocate(capacity: 1)
          \(pointerName).initialize(to: \(valueName))
          let \(bitsName) = Int64(Int(bitPattern: \(pointerName)))
          """
        )
        return bitsName

      case .allocateExistentialValue(let inner, let name, let protocolTypes):
        let inner = inner.render(&printer, placeholder)
        let existentialType = SwiftKitPrinting.renderExistentialType(protocolTypes)
        let existentialName = "\(name)Existential$"
        let boxedName = "\(name)Boxed$"

        // Bind at existential type first: for `some P` the static result type
        // is the opaque type, not `(any P)` — binding here erases it to the
        // existential so the boxing helper below can open it uniformly.
        printer.print("let \(existentialName): \(existentialType) = \(inner)")

        // With ImplicitOpenExistentials, passing the existential to the generic
        // helper opens it, so T is the dynamic type. Without the feature, T would
        // be the existential type itself, so it has to be opened explicitly.
        printer.print(
          """
          func \(name)Box$<T>(_ value: T) -> (Int64, Int64) {
            let pointer = UnsafeMutablePointer<T>.allocate(capacity: 1)
            pointer.initialize(to: value)
            let metadataPointer = unsafeBitCast(T.self, to: UnsafeRawPointer.self)
            return (Int64(Int(bitPattern: pointer)), Int64(Int(bitPattern: metadataPointer)))
          }
          #if hasFeature(ImplicitOpenExistentials)
          let \(boxedName) = \(name)Box$(\(existentialName))
          #else
          let \(boxedName) = _openExistential(\(existentialName), do: \(name)Box$)
          #endif
          """
        )
        return boxedName

      case .pointee(let inner):
        let inner = inner.render(&printer, placeholder)
        return "\(inner).pointee"

      case .closureLowering(let parameters, let nativeResult, let functionType):
        let isThrowing = functionType.isThrowing
        if asyncArgument {
          // A callback in a tuple can escape the async call. Its closure owns the global reference.
          printer.print("let \(placeholder)$holder = SwiftJava.JavaObjectHolder(object: \(placeholder)!, environment: environment)")
        }
        var printer = SwiftPrinter()

        let methodSignature = MethodSignature(
          resultType: nativeResult.javaType,
          parameterTypes: parameters.flatMap {
            $0.parameters.map { parameter in
              guard case .concrete(let type) = parameter.type else {
                fatalError("Closures do not support Java generics")
              }
              return type
            }
          }
        )

        let names = parameters.flatMap { $0.parameters.map(\.name) }
        let closureParameters = !parameters.isEmpty ? "\(names.joined(separator: .comma)) in" : ""
        printer.print("{ \(closureParameters)")
        printer.indent()
        if asyncArgument {
          // Swift may invoke the callback on another thread after a suspension.
          printer.print("let environment = try! JavaVirtualMachine.shared().environment()")
          let tryKeyword = isThrowing ? "try " : ""
          printer.print("return \(tryKeyword)withExtendedLifetime(\(placeholder)$holder) { holder in")
          printer.indent()
          printer.print("let \(placeholder) = holder.object")
        }

        // TODO: Add support for types that are lowered to multiple parameters in closures
        let arguments = parameters.map {
          $0.conversion.render(&printer, $0.parameters.first!.name)
        }


        let methodName =
          if !isThrowing, let known = KnownJavaFunctionalInterface.find(methodSignature) {
            known.method
          } else {
            "apply"
          }

        printer.print(
          """
          let class$ = environment.swiftInterface.GetObjectClass(environment, \(placeholder))
          let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "\(methodName)", "\(methodSignature.mangledName)")!
          environment.swiftInterface.DeleteLocalRef(environment, class$)
          let arguments$: [JNITypes.jvalue] = [\(arguments.joined(separator: .comma))]
          """
        )

        let upcall =
          "environment.swiftInterface.\(nativeResult.javaType.jniCallMethodAName)(environment, \(placeholder), methodID$, arguments$)"

        if isThrowing {
          // Check for a pending Java exception before converting the result,
          // since the conversion may itself call into JNI.
          if nativeResult.javaType.isVoid {
            printer.print(upcall)
            printer.print("try environment.rethrowPendingJavaException()")
          } else {
            printer.print("let upcallResult$ = \(upcall)")
            printer.print("try environment.rethrowPendingJavaException()")
            let result = nativeResult.conversion.render(&printer, "upcallResult$")
            printer.print("return \(result)")
          }
        } else {
          let result = nativeResult.conversion.render(&printer, upcall)

          if nativeResult.javaType.isVoid {
            printer.print(result)
          } else {
            printer.print("return \(result)")
          }
        }

        if asyncArgument {
          printer.outdent()
          printer.print("}")
        }
        printer.outdent()
        printer.print("}")

        return bindCallback(printer.finalize(), type: functionType)

      case .escapingClosureLowering(let syntheticFunction):
        var printer = SwiftPrinter()

        let fn = syntheticFunction.functionType
        let parameterNames = fn.parameters.enumerated().map { idx, param in
          (param.parameterName ?? "_\(idx)").javaSafeIdentifier
        }
        let closureParameters = parameterNames.joined(separator: .comma)
        let isVoid = fn.resultType.isVoid

        let javaInterfaceVar = "javaInterface_\(placeholder)$"

        // Build upcall arguments using UpcallConversionStep conversions
        var upcallArguments: [String] = []
        for (idx, conversion) in syntheticFunction.parameterConversions.enumerated() {
          var argPrinter = SwiftPrinter()
          let paramName = parameterNames[idx]
          let converted = conversion.render(&argPrinter, paramName)
          upcallArguments.append(converted)
        }

        // Build result conversion
        // Note: The Java interface is synchronous even for async closures.
        // The async nature is on the Swift side, inferred from the expected type.
        var resultPrinter = SwiftPrinter()
        // For throwing closures the wrap-java `apply` is declared `throws`, so a Java
        // exception from the upcall is rethrown in Swift as a `Throwable`.
        let tryKeyword = fn.isThrowing ? "try " : ""
        let upcallExpr = "\(tryKeyword)\(javaInterfaceVar).apply(\(upcallArguments.joined(separator: .comma)))"
        let resultConverted = syntheticFunction.resultConversion.render(&resultPrinter, upcallExpr)
        let resultPrefix = resultPrinter.finalize()

        // Note: async is part of the closure TYPE, not the closure literal syntax.
        // For closures without parameters, we can omit "in" entirely.
        let closureHeader =
          fn.parameters.isEmpty
          ? "{"
          : "{ \(closureParameters) in"

        // Construct the generated `@JavaInterface` wrap-java struct.
        // It will cause a new global ref on the javaThis, so no need for explicit global refs.
        // This object will be closed over by the closure we pass to Swift, and therefore keep alive the
        // Java side that we'll make an up-call into when the closure runs.
        printer.print(
          """
          {
            guard let \(placeholder) else {
              fatalError(\"\(placeholder) is null\")
            }
            let \(javaInterfaceVar) = \(syntheticFunction.javaInterfaceName)(javaThis: \(placeholder), environment: environment)
            return \(closureHeader)
              \(resultPrefix)\(isVoid ? resultConverted : "return \(resultConverted)")
            }
          }()
          """
        )

        return bindCallback(printer.finalize(), type: fn)

      case .initializeSwiftJavaWrapper(let inner, let wrapperName):
        let inner = inner.render(&printer, placeholder)
        return "\(wrapperName)(javaThis: \(inner), environment: environment)"

      case .optionalLowering(let valueConversion, let discriminatorName, let valueName):
        let value = valueConversion.render(&printer, valueName)
        return "\(discriminatorName) == 1 ? \(value) : nil"

      case .optionalChain(let inner):
        let inner = inner.render(&printer, placeholder)
        return "\(inner)?"

      case .optionalRaisingWidenIntegerType(
        let inner,
        let resultName,
        let valueType,
        let combinedSwiftType,
        let valueSizeInBytes
      ):
        let inner = inner.render(&printer, placeholder)
        let value = valueType == .boolean ? "$0 ? 1 : 0" : "$0"
        let combinedSwiftTypeName = combinedSwiftType.moduleAndName.name
        printer.print(
          """
          let \(resultName)_value$ = \(inner).map {
            \(combinedSwiftTypeName)(\(value)) << \(valueSizeInBytes * 8) | \(combinedSwiftTypeName)(1)
          } ?? 0
          """
        )
        return "\(resultName)_value$"

      case .optionalRaisingIndirectReturn(
        let inner,
        let resultName,
        let returnType,
        let discriminatorParameterName
      ):
        if !returnType.isVoid {
          printer.print("let \(resultName): \(returnType.swiftJNITypeName)")
        }
        printer.printIfBlock("let innerResult$ = \(placeholder)") { printer in
          let inner = inner.render(&printer, "innerResult$")
          if !returnType.isVoid {
            printer.print("\(resultName) = \(inner)")
          }
          printer.print(
            """
            var flag$ = Int8(1)
            environment.swiftInterface.SetByteArrayRegion(environment, \(discriminatorParameterName), 0, 1, &flag$)
            """
          )
        }
        printer.printBraceBlock("else") { printer in
          if !returnType.isVoid {
            printer.print("\(resultName) = \(returnType.swiftJniPlaceholderExpr)")
          }
          printer.print(
            """
            var flag$ = Int8(0)
            environment.swiftInterface.SetByteArrayRegion(environment, \(discriminatorParameterName), 0, 1, &flag$)
            """
          )
        }
        if !returnType.isVoid {
          return resultName
        } else {
          return ""
        }

      case .genericValueIndirectReturn(let inner, let swiftFunctionResultType, let outArgumentName):
        let inner = inner.render(&printer, placeholder)
        printer.printBraceBlock("do") { printer in
          printer.print(
            """
            environment.swiftInterface.SetLongField(environment, \(outArgumentName), _JNIMethodIDCache._OutSwiftGenericInstance.selfPointer, \(inner))
            let metadataPointer = unsafeBitCast(\(swiftFunctionResultType).self, to: UnsafeRawPointer.self)
            let metadataPointerBits$ = Int64(Int(bitPattern: metadataPointer))
            environment.swiftInterface.SetLongField(environment, \(outArgumentName), _JNIMethodIDCache._OutSwiftGenericInstance.selfTypePointer, metadataPointerBits$.getJNIValue(in: environment))
            """
          )
        }
        return ""

      case .existentialValueIndirectReturn(let inner, let outArgumentName):
        let boxed = inner.render(&printer, placeholder)
        printer.printBraceBlock("do") { printer in
          printer.print(
            """
            let (selfPointerBits$, selfTypePointerBits$) = \(boxed)
            environment.swiftInterface.SetLongField(environment, \(outArgumentName), _JNIMethodIDCache._OutSwiftGenericInstance.selfPointer, selfPointerBits$.getJNIValue(in: environment))
            environment.swiftInterface.SetLongField(environment, \(outArgumentName), _JNIMethodIDCache._OutSwiftGenericInstance.selfTypePointer, selfTypePointerBits$.getJNIValue(in: environment))
            """
          )
        }
        return ""

      case .constructor(let swiftType, let arguments):
        let args = arguments.map { name, value in
          let value = value.render(&printer, placeholder)
          if let name {
            return "\(name): \(value)"
          } else {
            return value
          }
        }
        let argsStr = args.joined(separator: .comma)
        return "\(swiftType)(\(argsStr))"

      case .method(let inner, let methodName, let arguments):
        let inner = inner.render(&printer, placeholder)
        let args = arguments.map { name, value in
          let value = value.render(&printer, placeholder)
          if let name {
            return "\(name): \(value)"
          } else {
            return value
          }
        }
        let argsStr = args.joined(separator: .comma)
        return "\(inner).\(methodName)(\(argsStr))"

      case .member(let inner, let member):
        let inner = inner.render(&printer, placeholder)
        return "\(inner).\(member)"

      case .optionalMap(let inner):
        var printer = SwiftPrinter()
        printer.printBraceBlock("\(placeholder).map") { printer in
          let inner = inner.render(&printer, "$0")
          printer.print("return \(inner)")
        }
        return printer.finalize()

      case .asOptional(let inner):
        let inner = inner.render(&printer, placeholder)
        return "(\(inner) as Optional)"

      case .unwrapOptional(let inner, let name, let fatalErrorMessage):
        let unwrappedName = "\(name)_unwrapped$"
        let inner = inner.render(&printer, placeholder)
        printer.print(
          """
          guard let \(unwrappedName) = \(inner) else {
            fatalError("\(fatalErrorMessage)")
          }
          """
        )
        return unwrappedName

      case .asyncCompleteFuture(
        let swiftFunctionResultType,
        let nativeFunctionSignature,
        let isThrowing,
        let mode
      ):
        let cancellable = mode == .completableFuture
        let resultParameter = cancellable ? "result_sink" : "result_future"
        let receiver = cancellable ? "globalResultSink" : "globalFuture"
        var globalRefs = cancellable ? [] : [receiver]

        // Global ref all indirect returns
        for outParameter in nativeFunctionSignature.result.outParameters {
          printer.print(
            "let \(outParameter.name) = environment.swiftInterface.NewGlobalRef(environment, \(outParameter.name))"
          )
          globalRefs.append(outParameter.name)
        }

        let receiverInit =
          if cancellable {
            "SwiftJavaRuntimeSupport.SwiftAsyncResultSink(javaThis: \(resultParameter)!, environment: environment)"
          } else {
            "environment.swiftInterface.NewGlobalRef(environment, \(resultParameter))"
          }
        printer.print("let \(receiver) = \(receiverInit)")

        func printDo(printer: inout SwiftPrinter) {
          // Make sure try/await are printed when necessary and avoid duplicate, or wrong-order, keywords (which would cause warnings)
          let placeholderWithoutTry =
            if placeholder.hasPrefix("try ") {
              String(placeholder.dropFirst("try ".count))
            } else {
              placeholder
            }

          let tryAwaitString: String =
            if isThrowing {
              "try await"
            } else {
              "await"
            }
          let isVoid = swiftFunctionResultType.isVoid
          let binding = isVoid ? "" : "let swiftResult$ = "
          printer.print("\(binding)\(tryAwaitString) \(placeholderWithoutTry)")
          printer.print("let environment = try! JavaVirtualMachine.shared().environment()")
          if cancellable {
            printer.print("if \(receiver).isDone() { return }")
          }

          func printComplete(_ printer: inout SwiftPrinter, _ result: String) {
            if cancellable {
              printer.print(
                "\(receiver).complete(Optional<SwiftJava.JavaObject>(fromJNI: \(result), in: environment))"
              )
            } else {
              printer.print(
                "_ = environment.swiftInterface.CallBooleanMethodA(environment, globalFuture, _JNIMethodIDCache.SimpleCompletableFuture.complete, [JNITypes.objectValue(\(result))])"
              )
            }
          }

          if isVoid {
            printComplete(&printer, "nil")
          } else {
            // This runs on a thread of Swift's cooperative pool, which never returns to Java, so without
            // a frame of their own the local refs made here would live until the thread detaches.
            printer.printBraceBlock("try! environment.withLocalFrame") { printer in
              let inner = nativeFunctionSignature.result.conversion.render(&printer, "swiftResult$")
              let result: String
              if nativeFunctionSignature.result.javaType.isVoid {
                // The result was written to the out parameters.
                result = "nil"
              } else if nativeFunctionSignature.result.javaType.requiresBoxing {
                printer.print(
                  "let boxedResult$ = SwiftJavaRuntimeSupport._JNIBoxedConversions.box(\(inner), in: environment)"
                )
                result = "boxedResult$"
              } else {
                result = inner
              }
              printComplete(&printer, result)
            }
          }
        }

        // Only transfer the owned inputs. Keep the task Sendable so it cannot capture arena pointers or JNIEnv.
        var inputs = [receiver] + nativeFunctionSignature.result.outParameters.map(\.name)
        if let name = nativeFunctionSignature.asyncReceiverName { inputs.append(name) }
        func bindings(_ names: [String]) -> String {
          let all = inputs + names
          return all.count == 1 ? receiver : "(\(all.joined(separator: .comma)))"
        }
        let arguments = nativeFunctionSignature.asyncArguments
        printer.print("nonisolated(unsafe) let task$inputs = \(bindings(arguments.map(\.capture)))")
        // A local function inherits the thunk's isolation, including a module's default MainActor.
        printer.printBraceBlock("@Sendable func task$body() async") { printer in
          printer.print("let \(bindings(arguments.map(\.binding))) = task$inputs")
          if !globalRefs.isEmpty {
            printer.printBraceBlock("defer") { printer in
              // Defer might run on any thread, so we need to reattach.
              printer.print("let deferEnvironment = try! JavaVirtualMachine.shared().environment()")
              for globalRef in globalRefs {
                printer.print("deferEnvironment.swiftInterface.DeleteGlobalRef(deferEnvironment, \(globalRef))")
              }
            }
          }
          if isThrowing {
            printer.printBraceBlock("do") { printer in
              printDo(printer: &printer)
            }
            printer.printBraceBlock("catch") { printer in
              // We might not be on the same thread after the suspension, so we need to attach the thread again.
              printer.print("let catchEnvironment = try! JavaVirtualMachine.shared().environment()")
              if cancellable {
                printer.print("if \(receiver).isDone() { return }")
                printer.print("\(receiver).fail(error, in: catchEnvironment)")
              } else {
                printer.print(
                  "catchEnvironment.completeFutureExceptionally(error, future: globalFuture, method: _JNIMethodIDCache.SimpleCompletableFuture.completeExceptionally)"
                )
              }
            }
          } else {
            printDo(printer: &printer)
          }
        }

        func startTask(_ printer: inout SwiftPrinter, _ initializer: String) {
          let task = "\(initializer)(operation: task$body)"
          printer.print(cancellable ? "\(receiver).bind(\(task))" : "_ = \(task)")
        }

        printer.printHashIfBlock("swift(>=6.2)") { printer in
          printer.printIfBlock("#available(macOS 26.0, iOS 26.0, watchOS 26.0, tvOS 26.0, *)") { printer in
            startTask(&printer, "Task.immediate")
            printer.print("return")
          }
        }
        startTask(&printer, "Task")

        return ""

      case .closure(let args, let body):
        var printer = SwiftPrinter()
        printer.printBraceBlock("", parameters: args) { printer in
          let body = body.render(&printer, placeholder)
          if !body.isEmpty {
            printer.print("return \(body)")
          }
        }
        return printer.finalize()

      case .labelessAssignmentOfVariable(let name, let swiftType):
        return "\(swiftType)(\(JNISwift2JavaGenerator.indirectVariableName(for: name.render(&printer, placeholder))))"

      case .aggregate(let variable, let steps):
        precondition(!steps.isEmpty, "Aggregate must contain steps")
        printer.print("let \(variable) = \(placeholder)")
        let steps = steps.map {
          $0.render(&printer, variable)
        }
        return steps.last!

      case .replacingPlaceholder(let inner, let newPlaceholder):
        let newPlaceholder = newPlaceholder.render(&printer, placeholder)
        return inner.render(&printer, newPlaceholder)

      case .labelessInitializer(let inner, let swiftType):
        let inner = inner.render(&printer, placeholder)
        return "\(swiftType)(\(inner))"

      case .jniByteArrayToUnsafeRawBufferPointer(let inner, let name, let mutable):
        let inner = inner.render(&printer, placeholder)
        let countVar = "\(name)$count"
        let ptrVar = "\(name)$ptr"
        let rbpVar = "\(name)$rbp"
        let bufferPointerType = mutable ? "UnsafeMutableRawBufferPointer" : "UnsafeRawBufferPointer"
        let releaseMode = mutable ? "0" : "jint(JNI_ABORT)"
        printer.print(
          """
          let \(countVar) = Int(environment.swiftInterface.GetArrayLength(environment, \(inner)))
          let \(ptrVar) = environment.swiftInterface.GetByteArrayElements(environment, \(inner), nil)!
          defer { environment.swiftInterface.ReleaseByteArrayElements(environment, \(inner), \(ptrVar), \(releaseMode)) }
          let \(rbpVar) = \(bufferPointerType)(start: \(ptrVar), count: \(countVar))
          """
        )
        return rbpVar

      case .tupleConstruct(let elements):
        let parts = elements.enumerated().map { idx, element in
          let converted = element.conversion.render(&printer, "\(placeholder)_\(idx)", asyncArgument: asyncArgument)
          if let label = element.label {
            return "\(label): \(converted)"
          } else {
            return converted
          }
        }
        return "(\(parts.joined(separator: .comma)))"

      case .tupleDestructure(let elements):
        let tupleVar = "tupleResult$"
        printer.print("let \(tupleVar) = \(placeholder)")
        for element in elements {
          let accessor = element.label ?? "\(element.index)"
          let converted = element.conversion.render(&printer, "\(tupleVar).\(accessor)")
          switch element.javaType {
          case .void: break
          case .boolean, .byte, .char, .short, .int, .long, .float, .double:
            let setMethodName = element.javaType.jniSetArrayRegionMethodName
            printer.print("var element_\(element.index)_jni$ = \(converted)")
            printer.print(
              "environment.swiftInterface.\(setMethodName)(environment, \(element.outParamName), 0, 1, &element_\(element.index)_jni$)"
            )
          case .class, .array:
            printer.print("let element_\(element.index)_jni$ = \(converted)")
            printer.print(
              "environment.swiftInterface.SetObjectArrayElement(environment, \(element.outParamName), 0, element_\(element.index)_jni$)"
            )
          }
        }
        return ""
      }
    }
  }

  enum NativeSwiftConversionCheck {
    case check32BitIntOverflow(typeWithMinAndMax: SwiftType)

    // Returns the check string
    func render(_ printer: inout SwiftPrinter, _ placeholder: String) -> String {
      switch self {
      case .check32BitIntOverflow(let minMaxSource):
        return "\(placeholder) >= \(minMaxSource).min && \(placeholder) <= \(minMaxSource).max"
      }
    }
  }
}
