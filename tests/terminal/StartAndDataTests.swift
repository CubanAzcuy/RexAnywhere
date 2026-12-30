import CoreHostApi
import CoreHostImpl
import CoreTerminalUI
import DataRexApi
import DataRexReadOnly
import DataServersApi
import DataServersFile
import Foundation
@testable import SharedApp
import XCTest

/// Where the terminal keeps its data, which server it starts with, and the server that is only looked at.
@MainActor
final class StartAndDataTests: XCTestCase {
    private var folder = ""

    override func setUp() async throws { folder = newFolder() }
    override func tearDown() async throws { try? FileManager.default.removeItem(atPath: folder) }

    // MARK: The data folder

    func testTheFolderIsTheTerminalsOwn_neverTheDesktopApps() throws {
        let folders = SystemDataFolders(environment: [:], home: folder)
        let usual = try DataFolderChoice(asked: nil, appName: terminalAppName, desktopAppName: desktopAppName, folders: folders)
        XCTAssertEqual(usual.path, folders.resolved(folders.folder(appName: terminalAppName)))
        XCTAssertTrue(FileManager.default.fileExists(atPath: usual.path))
        XCTAssertFalse(usual.path.contains(desktopAppName))

        let desktop = folders.folder(appName: desktopAppName)
        for asked in [desktop, desktop + "/settings"] {
            XCTAssertThrowsError(try DataFolderChoice(asked: asked, appName: terminalAppName, desktopAppName: desktopAppName, folders: folders)) { error in
                XCTAssertEqual(error as? DataFolderChoice.Refused, .desktopAppFolder(folders.resolved(asked)))
            }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: desktop), "refusing made nothing there")

        let asked = try DataFolderChoice(asked: folder + "/mine", appName: terminalAppName, desktopAppName: desktopAppName, folders: folders)
        XCTAssertEqual(asked.path, folders.resolved(folder + "/mine"))
    }

    func testTheSavedServersAreOneFileInThatFolder() throws {
        let servers = FileServers(folder: folder)
        XCTAssertEqual(servers.all, [])
        XCTAssertNil(servers.current)
        var changes = 0
        servers.onChange = { changes += 1 }
        servers.save(SavedServer(address: denAddress, name: "Den"))
        servers.save(SavedServer(address: denAddress, name: "The den"))
        servers.setCurrent(denAddress)
        XCTAssertEqual(changes, 3)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder), [FileServers.fileName])

        let again = FileServers(folder: folder)
        XCTAssertEqual(again.all, [SavedServer(address: denAddress, name: "The den")])
        XCTAssertEqual(again.current, denAddress)
        again.remove(SavedServer(address: denAddress))
        XCTAssertEqual(FileServers(folder: folder).all, [])
        XCTAssertNil(FileServers(folder: folder).current)
        // A terminal sends no notifications, and never puts the system's question.
        XCTAssertFalse(again.notifiesWhenWaiting)
        XCTAssertTrue(again.askedForNotifications)
    }

    // MARK: The first server

    func testItStartsWithTheServerAskedFor_elseTheLast_elseTheRexItRunsIn() {
        let here = "unix:///tmp/rex-of-a-test.sock"
        // Nothing saved, in a Rex terminal: that Rex, saved as this computer.
        var rex = FakeRex(), servers = FileServers(folder: folder)
        connectAtStart(TerminalWiring(rex: rex, servers: servers), asked: nil, here: here)
        XCTAssertEqual(rex.connected, [here])
        XCTAssertEqual(servers.all, [SavedServer(address: here, name: "This computer")])

        // The one used last wins over the Rex it runs in.
        servers.save(SavedServer(address: denAddress))
        servers.setCurrent(denAddress)
        rex = FakeRex()
        connectAtStart(TerminalWiring(rex: rex, servers: servers), asked: nil, here: here)
        XCTAssertEqual(rex.connected, [denAddress])

        // The one asked for wins over both, and is the last one from then on.
        rex = FakeRex()
        connectAtStart(TerminalWiring(rex: rex, servers: servers), asked: "http://attic.example:7777", here: here)
        XCTAssertEqual(rex.connected, ["http://attic.example:7777"])
        XCTAssertEqual(servers.current, "http://attic.example:7777")
        XCTAssertEqual(servers.all.count, 3)

        // Nothing at all: no connection, and the list of servers is the first screen.
        let other = newFolder()
        defer { try? FileManager.default.removeItem(atPath: other) }
        rex = FakeRex()
        servers = FileServers(folder: other)
        connectAtStart(TerminalWiring(rex: rex, servers: servers), asked: nil, here: nil)
        XCTAssertEqual(rex.connected, [])
        XCTAssertNil(servers.current)
    }

    // MARK: Only looking

    func testAReadOnlyServerReadsAndRefusesEveryChange() async throws {
        let fake = FakeRex()
        fake.snapshot = work
        fake.screens["b2"] = "$ ls"
        let rex = ReadOnlyRex(fake)
        rex.connect(to: denAddress)
        XCTAssertEqual(rex.link, .connected(denAddress))
        XCTAssertEqual(rex.snapshot, work)
        let text = try await rex.screen(of: shell).text
        XCTAssertEqual(text, "$ ls")
        _ = try await rex.modes(of: shell)
        _ = try await rex.readsLines(of: shell)

        let changes: [() async throws -> Void] = [
            { try await rex.send("x", to: shell) }, { try await rex.type("x", in: shell) }, { try await rex.paste("x", to: shell) },
            { try await rex.press(TerminalKey(.enter), in: shell) }, { try await rex.scroll(3, in: shell) },
            { try await rex.upload([], to: shell) { _ in } }, { _ = try await rex.newSession(label: "", TerminalProgram()) },
            { _ = try await rex.newWindow(in: "s1", TerminalProgram()) }, { try await rex.rename(window: work.sessions[0].windows[0], in: "s1", to: "x") },
            { try await rex.close(shell) }, { try await rex.close(session: "s1") },
        ]
        for change in changes {
            do {
                try await change()
                XCTFail("a change went through")
            } catch {
                XCTAssertTrue(error is ReadOnlyRefusal, "\(error)")
            }
        }
        XCTAssertEqual(rex.refused, changes.count)
        XCTAssertEqual(fake.writes, [])
    }
}
