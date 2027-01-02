// swift-tools-version:6.4
import PackageDescription

/// Graphite: the Mac Toolbox of the Carbon era, in pure Swift.
///
/// - `GraphiteCore`: the values everything else uses: points and
///   rectangles, four-character codes, errors, Pascal strings and MacRoman,
///   Mac dates, fixed-point and extended numbers, big-endian reading and
///   writing, the Script Manager's answers and Gestalt's table.
/// - `GraphiteTasks`: the Time Manager, Multiprocessing Services and
///   atomic operations on a program's memory.
/// - `GraphiteFiles`: the File Manager over a POSIX file system: FSSpecs,
///   folder IDs, forks, resource forks and Finder info in AppleDouble
///   files, catalog information, aliases and special folders.
/// - `GraphiteResources`: resource maps, resource files written back, the
///   chain of open files, and the typed resources read so far.
/// - `GraphiteAutomation`: descriptors, lists, records and Apple events,
///   coercions, and the application's handlers.
/// - `Graphite2D`: QuickDraw's pixels, colors, regions, patterns and
///   transfer modes, ports, devices and offscreen worlds.
/// - `GraphiteText`: fonts, the Font Manager's families, the built-in
///   system font, and QuickDraw's text.
/// - `GraphiteSound`: sampled sounds from 'snd ' resources and AIFF files,
///   the codecs that decode them, and the channels and mixer that play them.
/// - `GraphiteWindows`: the Window Manager: windows of every class, the
///   window list, FindWindow, zooming and collapsing, the visible and
///   update regions, and the content's buffer the host flushes.
/// - `GraphiteMenus`: the Menu Manager: menus and their items, the menu
///   bar, and the 'MENU' resources that define them.
/// - `GraphiteControls`: the Control Manager: controls of the five kinds,
///   their values, parts and states, the window's list of them, and the
///   'CNTL' resources that define them.
/// - `GraphiteViews`: HIObject's classes and HIView: a window's tree of
///   views, their frames, layout, states, hits, focus and what to draw.
/// - `GraphiteAppearance`: the Appearance Manager's theme: its metrics,
///   colors and fonts, and the shapes of its buttons, tracks, tabs, menus
///   and windows.
/// - `GraphiteDrawSprocket`: DrawSprocket over the host's screen: display
///   contexts, their states and front buffers, and gamma fades.
/// - `GraphiteInputSprocket`: InputSprocket over the host's keyboard: needs,
///   virtual elements and their states.
/// - `GraphiteNavigation`: the Standard File Package and Navigation
///   Services: the file pickers' lists, places, selections and replies.
/// - `Graphite`: re-exports the modules above.
///
/// Everything here depends only on the Swift standard library, the C
/// library (Glibc, Musl or Darwin), System (Apple's, or swift-system) and
/// Foundation, which it uses for bytes (`Data`, `ContiguousBytes`) and
/// property lists. `GraphiteText` also depends on swift-freetype, with the
/// `FreeType` trait.
let package = Package(
    name: "Graphite",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "GraphiteDialogDemo", targets: ["GraphiteDialogDemo"]),
        .library(
            name: "Graphite",
            targets: ["Graphite"]
        ),
        .library(
            name: "GraphiteCore",
            targets: ["GraphiteCore"]
        ),
        .library(
            name: "GraphiteTasks",
            targets: ["GraphiteTasks"]
        ),
        .library(
            name: "GraphiteFiles",
            targets: ["GraphiteFiles"]
        ),
        .library(
            name: "GraphiteResources",
            targets: ["GraphiteResources"]
        ),
        .library(
            name: "GraphiteAutomation",
            targets: ["GraphiteAutomation"]
        ),
        .library(
            name: "Graphite2D",
            targets: ["Graphite2D"]
        ),
        .library(
            name: "GraphiteText",
            targets: ["GraphiteText"]
        ),
        .library(
            name: "GraphiteSound",
            targets: ["GraphiteSound"]
        ),
        .library(
            name: "GraphiteMovieFile",
            targets: ["GraphiteMovieFile"]
        ),
        .library(
            name: "GraphiteWindows",
            targets: ["GraphiteWindows"]
        ),
        .library(
            name: "GraphiteMenus",
            targets: ["GraphiteMenus"]
        ),
        .library(
            name: "GraphiteControls",
            targets: ["GraphiteControls"]
        ),
        .library(
            name: "GraphiteViews",
            targets: ["GraphiteViews"]
        ),
        .library(
            name: "GraphiteAppearance",
            targets: ["GraphiteAppearance"]
        ),
        .library(
            name: "GraphiteDialogs",
            targets: ["GraphiteDialogs"]
        ),
        .library(name: "GraphiteLists", targets: ["GraphiteLists"]),
        .library(name: "GraphiteScrap", targets: ["GraphiteScrap"]),
        .library(name: "GraphiteNavigation", targets: ["GraphiteNavigation"]),
        .library(name: "GraphiteDrawSprocket", targets: ["GraphiteDrawSprocket"]),
        .library(name: "GraphiteInputSprocket", targets: ["GraphiteInputSprocket"]),
        .library(name: "GraphiteQuickTime", targets: ["GraphiteQuickTime"]),
        .library(name: "GraphiteCacaoHost", targets: ["GraphiteCacaoHost"]),
        .library(name: "GraphiteCacaoRenderer", targets: ["GraphiteCacaoRenderer"]),
        .library(name: "GraphiteEvents", targets: ["GraphiteEvents"]),
        .library(name: "GraphiteMemory", targets: ["GraphiteMemory"]),
        .library(name: "GraphiteMixedMode", targets: ["GraphiteMixedMode"]),
        // QuickDraw's C API. CMake builds the library to install, with its
        // soname and export list.
        .library(name: "QuickDraw", type: .dynamic, targets: ["GraphiteQuickDrawABI"]),
        // The Toolbox as one shared library, QuickDraw's C functions with it:
        // for programs whose libraries (a QuickDraw, a Window Manager) must
        // share one QuickDraw, one Resource Manager and one event queue.
        .library(name: "GraphiteToolbox", type: .dynamic, targets: [
            "GraphiteCore", "GraphiteTasks", "GraphiteFiles", "GraphiteResources", "GraphiteAutomation",
            "Graphite2D", "GraphiteText", "GraphiteSound", "GraphiteWindows", "GraphiteMenus",
            "GraphiteControls", "GraphiteViews", "GraphiteAppearance", "GraphiteDialogs", "GraphiteEvents",
            "GraphiteLists", "GraphiteScrap", "GraphiteMemory", "GraphiteMixedMode", "GraphiteQuickDrawABI",
            "GraphiteNavigation",
        ]),
    ],
    // FreeType reads outline fonts; builds without it keep the bitmap font.
    traits: [
        .trait(name: "FreeType", description: "Outline fonts through FreeType"),
        .default(enabledTraits: ["FreeType"]),
    ],
    dependencies: [
        .package(url: "https://github.com/PureSwift/Cacao.git", from: "0.8.2"),
        .package(url: "https://github.com/apple/swift-system.git", from: "1.9.0"),
        .package(url: "https://github.com/PureSwift/swift-freetype.git", from: "0.1.1"),
    ],
    targets: [
        .executableTarget(name: "GraphiteDialogDemo", dependencies: ["GraphiteCore", "Graphite2D", "GraphiteWindows", "GraphiteDialogs", "GraphiteCacaoHost", .product(name: "CacaoHost", package: "Cacao")], path: "Examples/GraphiteDialogDemo"),
        .target(
            name: "GraphiteCore"
        ),
        .target(
            name: "GraphiteTasks",
            dependencies: ["GraphiteCore"]
        ),
        .target(
            name: "GraphiteMovieFile",
            dependencies: ["GraphiteCore"]
        ),
        .testTarget(
            name: "GraphiteMovieFileTests",
            dependencies: ["GraphiteMovieFile", "GraphiteCore"]
        ),
        .target(
            name: "GraphiteFiles",
            dependencies: [
                "GraphiteCore",
                // Apple's System on macOS, or one installed with CMake: else
                // swift-system's package.
                .product(
                    name: "SystemPackage",
                    package: "swift-system",
                    condition: .when(platforms: [.linux, .android, .windows, .wasi, .openbsd])
                )
            ]
        ),
        .target(
            name: "GraphiteResources",
            dependencies: ["GraphiteCore", "GraphiteFiles"]
        ),
        .target(
            name: "GraphiteAutomation",
            dependencies: ["GraphiteCore", "GraphiteFiles", "GraphiteEvents"]
        ),
        .target(
            name: "Graphite2D",
            dependencies: ["GraphiteCore", "GraphiteFiles", "GraphiteResources"]
        ),
        // QuickDraw's headers, and the C stubs of the functions
        // GraphiteQuickDrawABI doesn't implement yet. Tools/quickdraw-abi
        // generates them.
        .target(
            name: "CQuickDraw",
            exclude: ["QuickDraw.exp", "QuickDraw.vers"]
        ),
        // QuickDraw's C functions over Graphite2D, one `@c @implementation` each.
        .target(
            name: "GraphiteQuickDrawABI",
            dependencies: ["CQuickDraw", "GraphiteCore", "Graphite2D", "GraphiteText"]
        ),
        .target(
            name: "GraphiteText",
            dependencies: [
                "GraphiteCore", "Graphite2D",
                .product(name: "FreeTypeSwift", package: "swift-freetype", condition: .when(traits: ["FreeType"])),
            ]
        ),
        .target(
            name: "GraphiteSound",
            dependencies: ["GraphiteCore"]
        ),
        .target(
            name: "GraphiteWindows",
            dependencies: ["GraphiteCore", "Graphite2D", "GraphiteAppearance"]
        ),
        .target(
            name: "GraphiteMenus",
            dependencies: ["GraphiteCore", "Graphite2D", "GraphiteAppearance", "GraphiteText"]
        ),
        .target(
            name: "GraphiteControls",
            dependencies: ["GraphiteCore", "Graphite2D", "GraphiteAppearance", "GraphiteText", "GraphiteViews"]
        ),
        .target(
            name: "GraphiteViews",
            dependencies: ["GraphiteCore", "Graphite2D"]
        ),
        .target(
            name: "GraphiteAppearance",
            dependencies: ["GraphiteCore", "Graphite2D"]
        ),
        .target(
            name: "GraphiteDialogs",
            dependencies: ["GraphiteCore", "Graphite2D", "GraphiteText", "GraphiteWindows", "GraphiteControls", "GraphiteResources", "GraphiteEvents"]
        ),
        .target(name: "GraphiteLists", dependencies: ["GraphiteCore"]),
        .target(name: "GraphiteScrap", dependencies: ["GraphiteCore"]),
        .target(name: "GraphiteNavigation", dependencies: ["GraphiteCore", "GraphiteFiles", "GraphiteDialogs"]),
        .target(name: "GraphiteDrawSprocket", dependencies: ["GraphiteCore", "Graphite2D"]),
        .target(name: "GraphiteInputSprocket", dependencies: ["GraphiteCore", "GraphiteEvents"]),
        .target(name: "GraphiteQuickTime", dependencies: ["GraphiteCore", "Graphite2D"]),
        .target(name: "GraphiteCacaoHost", dependencies: ["GraphiteCore", "GraphiteWindows", "GraphiteDialogs", "GraphiteEvents", "GraphiteCacaoRenderer", .product(name: "CacaoHost", package: "Cacao"), .product(name: "CacaoRender", package: "Cacao")]),
        .target(name: "GraphiteCacaoRenderer", dependencies: ["GraphiteCore", "Graphite2D", "GraphiteWindows", "GraphiteControls", "GraphiteDialogs", .product(name: "CacaoRender", package: "Cacao")]),
        .target(name: "GraphiteEvents", dependencies: ["GraphiteCore"]),
        .target(name: "GraphiteMemory", dependencies: ["GraphiteCore"]),
        .target(name: "GraphiteMixedMode", dependencies: ["GraphiteCore", "GraphiteMemory"]),
        .target(
            name: "Graphite",
            dependencies: ["GraphiteCore", "GraphiteTasks", "GraphiteFiles", "GraphiteResources", "GraphiteAutomation", "Graphite2D", "GraphiteText", "GraphiteSound", "GraphiteWindows", "GraphiteMenus", "GraphiteControls", "GraphiteViews", "GraphiteAppearance", "GraphiteDialogs", "GraphiteEvents", "GraphiteLists", "GraphiteScrap", "GraphiteDrawSprocket", "GraphiteInputSprocket", "GraphiteQuickTime", "GraphiteNavigation"]
        ),
        .testTarget(
            name: "GraphiteCoreTests",
            dependencies: ["GraphiteCore"]
        ),
        .testTarget(
            name: "GraphiteTasksTests",
            dependencies: ["GraphiteTasks"]
        ),
        .testTarget(
            name: "GraphiteFilesTests",
            dependencies: ["GraphiteFiles"]
        ),
        .testTarget(
            name: "GraphiteResourcesTests",
            dependencies: ["GraphiteResources"]
        ),
        .testTarget(
            name: "GraphiteAutomationTests",
            dependencies: ["GraphiteAutomation", "GraphiteEvents"]
        ),
        .testTarget(
            name: "Graphite2DTests",
            dependencies: ["Graphite2D", "GraphiteFiles", "GraphiteResources"]
        ),
        .testTarget(
            name: "GraphiteTextTests",
            dependencies: ["GraphiteText"]
        ),
        .testTarget(
            name: "GraphiteSoundTests",
            dependencies: ["GraphiteSound"]
        ),
        .testTarget(
            name: "GraphiteWindowsTests",
            dependencies: ["GraphiteWindows", "GraphiteControls", "Graphite2D"]
        ),
        .testTarget(
            name: "GraphiteAppearanceTests",
            dependencies: ["GraphiteAppearance", "GraphiteCore", "Graphite2D"]
        ),
        .testTarget(
            name: "GraphiteMenusTests",
            dependencies: ["GraphiteMenus", "Graphite2D"]
        ),
        .testTarget(
            name: "GraphiteControlsTests",
            dependencies: ["GraphiteControls", "Graphite2D"]
        ),
        .testTarget(
            name: "GraphiteViewsTests",
            dependencies: ["GraphiteViews", "GraphiteCore", "Graphite2D"]
        ),
        .testTarget(
            name: "GraphiteDialogsTests",
            dependencies: ["GraphiteDialogs"]
        ),
        .testTarget(name: "GraphiteListsTests", dependencies: ["GraphiteLists"]),
        .testTarget(name: "GraphiteScrapTests", dependencies: ["GraphiteScrap"]),
        .testTarget(name: "GraphiteNavigationTests", dependencies: ["GraphiteNavigation", "GraphiteCore", "GraphiteFiles", "GraphiteDialogs"]),
        .testTarget(name: "GraphiteCacaoHostTests", dependencies: ["GraphiteCacaoHost", "GraphiteCore", "GraphiteDialogs", "GraphiteWindows", "Graphite2D", .product(name: "CacaoHost", package: "Cacao")]),
        .testTarget(name: "GraphiteDrawSprocketTests", dependencies: ["GraphiteDrawSprocket", "GraphiteCore", "Graphite2D"]),
        .testTarget(name: "GraphiteInputSprocketTests", dependencies: ["GraphiteInputSprocket", "GraphiteCore", "GraphiteEvents"]),
        .testTarget(name: "GraphiteQuickTimeTests", dependencies: ["GraphiteQuickTime", "GraphiteCore", "Graphite2D"]),
        .testTarget(name: "GraphiteEventsTests", dependencies: ["GraphiteEvents"]),
        .testTarget(name: "GraphiteMemoryTests", dependencies: ["GraphiteMemory"]),
        .testTarget(name: "GraphiteMixedModeTests", dependencies: ["GraphiteMixedMode", "GraphiteMemory"]),
        .testTarget(name: "GraphiteQuickDrawABITests", dependencies: ["GraphiteQuickDrawABI", "CQuickDraw", "GraphiteCore", "GraphiteText"])
    ]
)
