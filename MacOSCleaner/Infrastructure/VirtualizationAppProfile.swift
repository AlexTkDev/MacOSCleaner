import Foundation

/// Single source of truth for virtualization and container apps' user-data locations and ownership markers.
public struct VirtualizationAppProfile: Sendable {
    public let id: String
    public let bundleIDMatchers: [String]
    public let appNameMatchers: [String]
    public let homeVMDirectories: [String]
    public let userDataDirTokens: [String]
    public let userDataExtensions: Set<String>
    public let userDataExactFileNames: Set<String>

    public static let all: [VirtualizationAppProfile] = [
        VirtualizationAppProfile(
            id: "orbstack",
            bundleIDMatchers: ["dev.kdrag0n.macvirt", "dev.orbstack", "com.docker.orbstack", "orbstack"],
            appNameMatchers: ["orbstack"],
            homeVMDirectories: ["OrbStack", ".orbstack"],
            userDataDirTokens: ["orbstack", "orbstack_files", "orbstack files"],
            userDataExtensions: [],
            userDataExactFileNames: []
        ),
        VirtualizationAppProfile(
            id: "docker",
            bundleIDMatchers: ["com.docker.docker", "com.electron.dockerdesktop", "com.electron.docker-frontend"],
            appNameMatchers: ["docker desktop", "docker"],
            homeVMDirectories: [".docker"],
            // Deliberately avoid bare "docker" so project source folders like ~/Documents/app/docker stay untouched.
            userDataDirTokens: ["docker-desktop", "docker desktop", "docker_vm", "docker-vm"],
            userDataExtensions: [],
            userDataExactFileNames: ["docker.raw"]
        ),
        VirtualizationAppProfile(
            id: "parallels",
            bundleIDMatchers: ["com.parallels."],
            appNameMatchers: ["parallels desktop", "parallels"],
            homeVMDirectories: ["Parallels", "Applications (Parallels)", ".parallels_settings"],
            userDataDirTokens: ["parallels"],
            userDataExtensions: ["pvm"],
            userDataExactFileNames: []
        ),
        VirtualizationAppProfile(
            id: "vmware",
            bundleIDMatchers: ["com.vmware."],
            appNameMatchers: ["vmware fusion", "vmware"],
            homeVMDirectories: ["Virtual Machines.localized", "Virtual Machines"],
            userDataDirTokens: ["vmware", "virtual machines"],
            userDataExtensions: ["vmwarevm", "vmx"],
            userDataExactFileNames: []
        ),
        VirtualizationAppProfile(
            id: "virtualbox",
            bundleIDMatchers: ["org.virtualbox."],
            appNameMatchers: ["virtualbox"],
            homeVMDirectories: ["VirtualBox VMs"],
            userDataDirTokens: ["virtualbox", "virtualbox vms"],
            userDataExtensions: ["vbox", "vdi"],
            userDataExactFileNames: []
        ),
        VirtualizationAppProfile(
            id: "utm",
            bundleIDMatchers: ["com.utmapp."],
            appNameMatchers: ["utm"],
            homeVMDirectories: [],
            userDataDirTokens: ["utm vms", "utm_vms", "utm-vms"],
            userDataExtensions: ["utm"],
            userDataExactFileNames: []
        ),
        VirtualizationAppProfile(
            id: "rancher",
            bundleIDMatchers: ["io.rancherdesktop.app", "io.rancher.desktop"],
            appNameMatchers: ["rancher desktop"],
            homeVMDirectories: [".rd", ".local/share/rancher-desktop"],
            userDataDirTokens: ["rancher-desktop", "rancher desktop"],
            userDataExtensions: [],
            userDataExactFileNames: []
        ),
        VirtualizationAppProfile(
            id: "podman",
            bundleIDMatchers: ["io.podmandesktop.", "io.podman_desktop.", "io.podman."],
            appNameMatchers: ["podman desktop", "podman"],
            homeVMDirectories: [".local/share/containers/podman"],
            userDataDirTokens: ["podman-desktop", "podman desktop", "podman-machine"],
            userDataExtensions: [],
            userDataExactFileNames: []
        ),
        VirtualizationAppProfile(
            id: "multipass",
            bundleIDMatchers: ["com.canonical.multipass"],
            appNameMatchers: ["multipass"],
            homeVMDirectories: [],
            userDataDirTokens: ["multipass"],
            userDataExtensions: [],
            userDataExactFileNames: []
        ),
        VirtualizationAppProfile(
            id: "qemu",
            bundleIDMatchers: ["qemu"],
            appNameMatchers: ["qemu"],
            homeVMDirectories: [".config/qemu"],
            userDataDirTokens: ["qemu"],
            userDataExtensions: ["qcow2"],
            userDataExactFileNames: []
        ),
    ]

    public static func matching(bundleID: String?, appName: String? = nil) -> VirtualizationAppProfile? {
        let bid = bundleID?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        if !bid.isEmpty {
            if let match = all.first(where: { profile in
                profile.bundleIDMatchers.contains { matcher in
                    if matcher.hasSuffix(".") {
                        return bid.hasPrefix(matcher)
                    }
                    return bid == matcher || bid.contains(matcher)
                }
            }) {
                return match
            }
        }

        let name = appName?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        guard !name.isEmpty else { return nil }
        return all.first { profile in
            profile.appNameMatchers.contains { matcher in
                if matcher == "utm" || matcher == "docker" {
                    return name == matcher || EvidenceProbe.wordBoundaryMatch(name, matcher)
                }
                return name == matcher || name.contains(matcher)
            }
        }
    }

    public func matchesUserDataEntry(name: String, isDirectoryOrPackage: Bool) -> Bool {
        let lowerName = name.lowercased()
        if userDataExactFileNames.contains(lowerName) {
            return true
        }
        let ext = (lowerName as NSString).pathExtension
        if !ext.isEmpty && userDataExtensions.contains(ext) {
            return true
        }
        if isDirectoryOrPackage && userDataDirTokens.contains(where: { lowerName.contains($0) }) {
            return true
        }
        return false
    }

    public func matchesUserDataPath(_ path: String) -> Bool {
        let lowerPath = NormalizedPath.lowercaseKey(path)
        let lastComponent = (lowerPath as NSString).lastPathComponent
        if userDataExactFileNames.contains(lastComponent) {
            return true
        }
        if userDataExtensions.contains(where: { ext in
            lowerPath.hasSuffix(".\(ext)") || lowerPath.contains(".\(ext)/")
        }) {
            return true
        }
        return userDataDirTokens.contains { lowerPath.contains($0) }
    }

    public func isHomeVMDirectory(_ path: String, home: String) -> Bool {
        let lowerPath = NormalizedPath.lowercaseKey(path)
        let lowerHome = NormalizedPath.lowercaseKey(home)
        return homeVMDirectories.contains { relative in
            let target = NormalizedPath.lowercaseKey(NormalizedPath.joinHome(lowerHome, relative))
            return NormalizedPath.isEqualOrDescendant(lowerPath, of: target)
        }
    }
}
