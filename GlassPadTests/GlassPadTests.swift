import AppKit
import Testing
@testable import GlassPad

struct GlassPadTests {
    @MainActor @Test func launcherFillsDisplayWithoutTitleBar() throws {
        let panel = try #require(NSApp.windows.compactMap { $0 as? LauncherPanel }.first)
        let screen = try #require(panel.screen)
        #expect(panel.frame == screen.frame)
        #expect(!panel.styleMask.contains(.titled))
        #expect(panel.canBecomeKey)
        #expect(!panel.isOpaque)
    }

    @Test func classicLayout() {
        #expect(LauncherGrid.columns == 7)
        #expect(LauncherGrid.rows == 5)
        #expect(LauncherGrid.capacity == 35)
    }

    @Test(arguments: [0, 1, 34, 35, 36, 69, 70, 71, 150])
    func pagination(count: Int) {
        let apps = Array(0..<count)
        let pages = LauncherGrid.pageCount(for: count)
        #expect(pages == (count + 34) / 35)
        let slices = (0..<pages).map { LauncherGrid.page($0, in: apps) }
        #expect(slices.dropLast().allSatisfy { $0.count == 35 })
        #expect(slices.flatMap { $0 } == apps)
        #expect(LauncherGrid.page(pages, in: apps).isEmpty)
    }
}
