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

extension Configuration {
  /// A Java class whose Swift name ``Configuration/renameClashingDependencyClasses(_:swiftTypePrefix:)`` changed.
  public struct RenamedClass: Equatable, Sendable {
    public let javaName: String
    public let oldSwiftName: String
    public let newSwiftName: String

    public init(javaName: String, oldSwiftName: String, newSwiftName: String) {
      self.javaName = javaName
      self.oldSwiftName = oldSwiftName
      self.newSwiftName = newSwiftName
    }
  }

  /// Gives dependency modules' Java classes a module-qualified Swift name where theirs clashes
  /// with one of this module's classes, so both can be wrapped.
  ///
  /// A module that extends a type declared in a dependency gets a Java class of its own for that
  /// type, with the same simple name as the dependency's class, for example
  /// `com.example.ValueInDependencyModule` next to `com.example.dep.ValueInDependencyModule`.
  /// Both map to `JavaValueInDependencyModule`, so this renames the dependency's class to
  /// `Java<Module>_ValueInDependencyModule`, along with its nested classes. Classes that don't
  /// clash keep their names.
  ///
  /// - Parameters:
  ///   - dependencyClasses: top-level Java classes of dependency modules, by fully qualified
  ///     name (for example `com.example.dep.ValueInDependencyModule`), to the module declaring them.
  ///   - swiftTypePrefix: the prefix `configure` put in front of the Swift names, for example `Java`.
  /// - Returns: the classes that were renamed, sorted by Java name.
  @discardableResult
  public mutating func renameClashingDependencyClasses(
    _ dependencyClasses: [String: String],
    swiftTypePrefix: String,
  ) -> [RenamedClass] {
    guard var classes = self.classes, !dependencyClasses.isEmpty else {
      return []
    }

    func topLevelJavaName(_ javaName: String) -> String {
      String(javaName.prefix(while: { $0 != "$" }))
    }
    let ownSwiftNames = Set(
      classes.filter { dependencyClasses[topLevelJavaName($0.key)] == nil }.values
    )

    var renamed: [RenamedClass] = []
    for (javaName, module) in dependencyClasses {
      guard let oldName = classes[javaName], ownSwiftNames.contains(oldName) else {
        continue
      }
      let simpleName = javaName.split(separator: ".").last.map(String.init) ?? javaName
      let newName = "\(swiftTypePrefix)\(module)_\(simpleName)"

      // The class itself and its nested classes (`Outer$Inner` -> `JavaOuter.Inner`)
      for (name, swiftName) in classes where name == javaName || name.hasPrefix("\(javaName)$") {
        guard swiftName == oldName || swiftName.hasPrefix("\(oldName).") else { continue }
        let newSwiftName = newName + swiftName.dropFirst(oldName.count)
        classes[name] = newSwiftName
        renamed.append(RenamedClass(javaName: name, oldSwiftName: swiftName, newSwiftName: newSwiftName))
      }
    }

    self.classes = classes
    return renamed.sorted(by: { $0.javaName < $1.javaName })
  }
}
