//
//  ProjectLinks.swift
//  DynamicNotch
//

import Foundation

/// The web addresses of this version and of the project it is based on.
nonisolated enum ProjectLinks {
    /// This modified version, as "owner/name" on GitHub.
    private static let repository = "ren-min-wan-sui/CapsuleNotch"

    static let source = "https://github.com/\(repository)"
    static let releases = "https://github.com/\(repository)/releases"
    static let tagsAPI = "https://api.github.com/repos/\(repository)/tags"

    static let originalSource = "https://github.com/jackson-storm/DynamicNotch"
}
