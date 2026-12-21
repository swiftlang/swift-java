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

import SwiftExtract

/// The part of one type's Swift thunks that goes in one `+SwiftJava.swift` output.
///
/// A build compiles one output per input file of the module, plus `<Module>Module+SwiftJava.swift`,
/// so thunks must only go in those. Usually a type has one part, in the output of the file
/// declaring it. A type declared in a dependency module has no such file here, so it is split:
/// see ``ThunkFilePlan``.
package struct ThunkFilePart {
  package let type: ExtractedNominalType

  /// Whether this part is the type's primary output, which holds its type-level thunks: JNI
  /// caches and bridges, the type metadata accessor, enum cases, generic openers. Exactly one
  /// part of a type is.
  package let isPrimaryOutput: Bool

  /// The members whose thunks this part holds.
  fileprivate let members: Members

  fileprivate enum Members {
    /// Every member of the type: a type that isn't split.
    case all
    /// Only these members, which may be none: one file's share of a split type.
    case only(Set<ObjectIdentifier>)
  }

  /// All of `type`'s thunks.
  package init(wholeOf type: ExtractedNominalType) {
    self.init(type: type, isPrimary: true, members: .all)
  }

  fileprivate init(type: ExtractedNominalType, isPrimary: Bool, members: Members) {
    self.type = type
    self.isPrimaryOutput = isPrimary
    self.members = members
  }

  package func includes(_ member: ExtractedFunc) -> Bool {
    switch members {
    case .all: true
    case .only(let members): members.contains(ObjectIdentifier(member))
    }
  }
}

/// Which `+SwiftJava.swift` output each part of each type's thunks goes in.
///
/// - A type this module declares: one part, in the declaring file's output, as before.
/// - A known type, like Foundation's `Data`: one part, in its own output (`Foundation+SwiftJava.swift`).
/// - A protocol a dependency declares: one part, its thunks share `fileprivate` helpers.
/// - A struct, class, enum or actor a dependency declares: each member's thunk goes in the output
///   of the file of this module that declares the member. The type-level thunks, and members with
///   no source file, go in `<Module>Module+SwiftJava.swift`, so where they go doesn't depend on
///   which files extend the type.
package struct ThunkFilePlan {
  /// Parts that go in `<Module>Module+SwiftJava.swift`.
  package private(set) var moduleFileParts: [ThunkFilePart] = []

  /// Parts that go in the output of an input file, by the input file's path.
  package private(set) var inputFileParts: [String: [ThunkFilePart]] = [:]

  /// - Parameter hasModuleFile: whether `<Module>Module+SwiftJava.swift` is written. When it
  ///   isn't (`singleType` mode), the type-level thunks go in the first member file by path.
  package init(types: some Sequence<ExtractedNominalType>, swiftModuleName: String, hasModuleFile: Bool) {
    for type in types {
      add(type, swiftModuleName: swiftModuleName, hasModuleFile: hasModuleFile)
    }
    moduleFileParts.sort(by: { $0.type.qualifiedName < $1.type.qualifiedName })
    for path in inputFileParts.keys {
      inputFileParts[path]!.sort(by: { $0.type.qualifiedName < $1.type.qualifiedName })
    }
  }

  private mutating func add(_ type: ExtractedNominalType, swiftModuleName: String, hasModuleFile: Bool) {
    let isSplit =
      switch type.swiftNominal.kind {
      case .actor, .class, .enum, .struct:
        type.swiftNominal.moduleName != swiftModuleName && type.swiftNominal.knownTypeKind == nil
      case .protocol:
        false
      }
    guard isSplit else {
      inputFileParts[type.sourceFilePath, default: []].append(ThunkFilePart(wholeOf: type))
      return
    }

    var membersByFile: [String: Set<ObjectIdentifier>] = [:]
    var membersWithoutFile: Set<ObjectIdentifier> = []
    for member in type.initializers + type.methods + type.variables {
      if let path = member.sourceFilePath {
        membersByFile[path, default: []].insert(ObjectIdentifier(member))
      } else {
        membersWithoutFile.insert(ObjectIdentifier(member))
      }
    }

    if hasModuleFile {
      moduleFileParts.append(ThunkFilePart(type: type, isPrimary: true, members: .only(membersWithoutFile)))
    } else if let primaryPath = membersByFile.keys.min() {
      let primaryMembers = membersByFile.removeValue(forKey: primaryPath)!.union(membersWithoutFile)
      inputFileParts[primaryPath, default: []].append(ThunkFilePart(type: type, isPrimary: true, members: .only(primaryMembers)))
    } else {
      inputFileParts[type.sourceFilePath, default: []].append(ThunkFilePart(wholeOf: type))
    }
    for (path, members) in membersByFile {
      inputFileParts[path, default: []].append(ThunkFilePart(type: type, isPrimary: false, members: .only(members)))
    }
  }
}
