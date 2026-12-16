import CoreGraphics
import ImageIO
import XCTest
@testable import ThemeManagerCore

final class CoreTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    /// Writes a solid-color PNG and returns its URL.
    @discardableResult
    private func makeImage(_ name: String, red: CGFloat, green: CGFloat, blue: CGFloat, in folder: URL? = nil) throws -> URL {
        let url = (folder ?? directory).appendingPathComponent(name)
        let context = CGContext(
            data: nil, width: 10, height: 10, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(srgbRed: red, green: green, blue: blue, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 10, height: 10))
        let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return url
    }

    // MARK: Dominant color

    func testDominantColor() throws {
        let blue = try makeImage("blue.png", red: 0, green: 0, blue: 1)
        XCTAssertEqual(try DominantColor.hex(of: blue), "#0000ff")
    }

    func testDominantColorRejectsNonImage() throws {
        let notes = directory.appendingPathComponent("notes.txt")
        try "not an image".write(to: notes, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try DominantColor.hex(of: notes))
    }

    // MARK: Library

    func testListOnlyImages() throws {
        try makeImage("red.png", red: 1, green: 0, blue: 0)
        try "not an image".write(to: directory.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)
        try FileManager.default.createDirectory(
            at: directory.appendingPathComponent("folder.png"), withIntermediateDirectories: true)

        let library = WallpaperLibrary(directory: directory)
        XCTAssertEqual(try library.list().map(\.lastPathComponent), ["red.png"])
    }

    func testImportCopiesWithoutOverwriting() throws {
        let inbox = directory.appendingPathComponent("inbox")
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        let source = try makeImage("photo.png", red: 0, green: 1, blue: 0, in: inbox)
        let library = WallpaperLibrary(directory: directory.appendingPathComponent("library"))

        XCTAssertEqual(try library.importImage(from: source).lastPathComponent, "photo.png")
        XCTAssertEqual(try library.importImage(from: source).lastPathComponent, "photo 2.png")
        XCTAssertEqual(try library.list().count, 2)
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
    }

    func testImportRejectsNonImage() throws {
        let notes = directory.appendingPathComponent("notes.txt")
        try "not an image".write(to: notes, atomically: true, encoding: .utf8)
        let library = WallpaperLibrary(directory: directory.appendingPathComponent("library"))
        XCTAssertThrowsError(try library.importImage(from: notes))
    }

    func testImportFromLibraryItselfIsNoOp() throws {
        let image = try makeImage("red.png", red: 1, green: 0, blue: 0)
        let library = WallpaperLibrary(directory: directory)
        XCTAssertEqual(try library.importImage(from: image), image)
        XCTAssertEqual(try library.list().count, 1)
    }

    // MARK: Wallpaper store

    func testPatchedIndexSetsEveryDesktopAndKeepsIdle() throws {
        let idle: [String: Any] = ["Content": ["Choices": [["Provider": "default"]]]]
        let store: [String: Any] = [
            "AllSpacesAndDisplays": ["Idle": idle, "Type": "idle"],
            "SystemDefault": ["Type": "idle", "Idle": idle],
            "Displays": ["D1": ["Desktop": ["Content": "old"], "Idle": idle, "Type": "individual"]],
            "Spaces": [
                "S1": ["Default": ["Type": "idle"], "Displays": ["D1": [String: Any]()]],
                "S2": ["Displays": [String: Any]()],
            ],
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: store, format: .binary, options: 0)
        let image = URL(fileURLWithPath: "/tmp/my wall.jpg")
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        let patched = try PropertyListSerialization.propertyList(
            from: WallpaperSetter.patchedIndex(data, image: image, now: now), format: nil) as! NSDictionary

        for path in ["SystemDefault", "Displays.D1", "Spaces.S1.Default", "Spaces.S1.Displays.D1"] {
            let entry = try XCTUnwrap(patched.value(forKeyPath: path) as? NSDictionary, path)
            XCTAssertEqual(entry["Type"] as? String, "individual", path)
            XCTAssertEqual(entry.value(forKeyPath: "Desktop.LastSet") as? Date, now, path)
            let choice = try XCTUnwrap((entry.value(forKeyPath: "Desktop.Content.Choices") as? [NSDictionary])?.first)
            XCTAssertEqual(choice["Provider"] as? String, "com.apple.wallpaper.choice.image")
            let configuration = try PropertyListSerialization.propertyList(
                from: XCTUnwrap(choice["Configuration"] as? Data), format: nil) as! NSDictionary
            let url = try XCTUnwrap(configuration.value(forKeyPath: "url.relative") as? String)
            XCTAssertTrue(url.hasPrefix("file:///"), url)
            XCTAssertTrue(url.hasSuffix("/my%20wall.jpg"), url)
        }
        // Screen saver settings and spaces without a default are not touched.
        XCTAssertEqual(patched.value(forKeyPath: "AllSpacesAndDisplays.Type") as? String, "idle")
        XCTAssertEqual(patched.value(forKeyPath: "Displays.D1.Idle") as? NSDictionary, idle as NSDictionary)
        XCTAssertNil(patched.value(forKeyPath: "Spaces.S2.Default"))
    }

    func testPatchedIndexRejectsGarbage() {
        XCTAssertThrowsError(try WallpaperSetter.patchedIndex(Data("nope".utf8), image: directory, now: Date()))
    }

    // MARK: Online sources

    private func queryItem(_ name: String, in url: URL) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
    }

    func testQueryDefaultsTo4KLandscape() {
        let query = SearchQuery()
        XCTAssertTrue(query.accepts(width: 3840, height: 2160))
        XCTAssertFalse(query.accepts(width: 2560, height: 1440))   // below 4K
        XCTAssertFalse(query.accepts(width: 4000, height: 6000))   // portrait
        XCTAssertFalse(query.accepts(width: 20000, height: 4000))  // panorama
    }

    func testQueryWithoutLimitsAcceptsAnything() {
        var query = SearchQuery()
        query.minimumResolution = ""
        query.landscapeOnly = false
        XCTAssertTrue(query.accepts(width: 800, height: 1200))
    }

    func testWallhavenURL() {
        var query = SearchQuery()
        query.text = " mountains "
        query.people = true
        query.anime = false
        query.sorting = .toplist
        let url = Wallhaven.url(query, page: 3)

        XCTAssertEqual(queryItem("q", in: url), "mountains")
        XCTAssertEqual(queryItem("categories", in: url), "101")
        XCTAssertEqual(queryItem("purity", in: url), "100")  // safe for work only
        XCTAssertEqual(queryItem("sorting", in: url), "toplist")
        XCTAssertEqual(queryItem("topRange", in: url), "1y")
        XCTAssertEqual(queryItem("atleast", in: url), "3840x2160")
        XCTAssertEqual(queryItem("ratios", in: url), "landscape")
        XCTAssertEqual(queryItem("page", in: url), "3")
        XCTAssertNil(queryItem("seed", in: url))
    }

    func testWallhavenURLRandomKeepsSeedAndDropsTopRange() {
        var query = SearchQuery()
        query.sorting = .random
        query.minimumResolution = ""
        query.landscapeOnly = false
        let url = Wallhaven.url(query, page: 2, seed: "abc123")

        XCTAssertEqual(queryItem("seed", in: url), "abc123")
        for name in ["topRange", "atleast", "ratios", "q"] {
            XCTAssertNil(queryItem(name, in: url), name)
        }
    }

    func testWallhavenDecode() throws {
        let json = """
        {"data":[{"id":"rqwpmj","url":"https://wallhaven.cc/w/rqwpmj","short_url":"https://whvn.cc/rqwpmj",
        "views":16086,"favorites":113,"source":"","purity":"sfw","category":"general",
        "dimension_x":3840,"dimension_y":2160,"resolution":"3840x2160","ratio":"1.78",
        "file_size":7952283,"file_type":"image/png","created_at":"2026-11-19 04:45:49",
        "colors":["#000000","#424153"],"path":"https://w.wallhaven.cc/full/rq/wallhaven-rqwpmj.png",
        "thumbs":{"large":"https://th.wallhaven.cc/lg/rq/rqwpmj.jpg",
        "original":"https://th.wallhaven.cc/orig/rq/rqwpmj.jpg","small":"https://th.wallhaven.cc/small/rq/rqwpmj.jpg"}}],
        "meta":{"current_page":1,"last_page":90,"per_page":24,"total":2142,"query":null,"seed":"V9d7kV"}}
        """
        let page = try Wallhaven.decode(Data(json.utf8))
        let wallpaper = try XCTUnwrap(page.items.first)

        XCTAssertEqual(page.total, 2142)
        XCTAssertEqual(page.next, "2|V9d7kV")
        XCTAssertEqual(wallpaper.id, "wallhaven-rqwpmj")
        XCTAssertEqual(wallpaper.fileName, "wallhaven-rqwpmj.png")
        XCTAssertEqual(wallpaper.aspectRatio, 16.0 / 9.0, accuracy: 0.001)
        XCTAssertEqual(wallpaper.colors, ["#000000", "#424153"])
    }

    func testWikimediaURL() {
        var query = SearchQuery()
        let featured = Wikimedia.url(query, offset: 50)
        XCTAssertEqual(
            queryItem("gsrsearch", in: featured),
            #"incategory:"Featured pictures on Wikimedia Commons" filetype:bitmap filew:>3839 fileh:>2159"#)
        XCTAssertEqual(queryItem("gsrsort", in: featured), "create_timestamp_desc")
        XCTAssertEqual(queryItem("gsroffset", in: featured), "50")

        query.text = "aurora"
        query.minimumResolution = ""
        let search = Wikimedia.url(query, offset: 0)
        XCTAssertEqual(queryItem("gsrsearch", in: search), "aurora filetype:bitmap")
        XCTAssertEqual(queryItem("gsrsort", in: search), "relevance")
    }

    func testWikimediaDecode() throws {
        func page(_ id: Int, _ index: Int, _ name: String, _ width: Int, _ height: Int) -> String {
            """
            "\(id)":{"pageid":\(id),"ns":6,"title":"File:\(name)","index":\(index),"imageinfo":[{"size":3192695,
            "width":\(width),"height":\(height),
            "thumburl":"https://thumb.wikimedia.org/wikipedia/commons/thumb/2/20/\(name)/960px-\(name)?utm_source=x",
            "url":"https://upload.wikimedia.org/wikipedia/commons/2/20/\(name)?utm_source=x"}]}
            """
        }
        let json = """
        {"continue":{"gsroffset":50,"continue":"gsroffset||"},"query":{"searchinfo":{"totalhits":14349},"pages":{
        \(page(2, 2, "Small_lake.jpg", 3840, 2160)),
        \(page(1, 1, "Big_lake.jpg", 7680, 4320)),
        \(page(3, 3, "Tall_tower.jpg", 4000, 6000)),
        \(page(4, 4, "Old_scan.tif", 6000, 4000))}}}
        """
        let result = try Wikimedia.decode(Data(json.utf8), query: SearchQuery())

        XCTAssertEqual(result.total, 14349)
        XCTAssertEqual(result.next, "50")
        // Search order, without the portrait and the TIFF.
        XCTAssertEqual(result.items.map(\.id), ["wikimedia-1", "wikimedia-2"])

        let big = result.items[0]  // wider than 4K: downloaded as a 3840 px rendition
        XCTAssertEqual(big.full.absoluteString,
                       "https://thumb.wikimedia.org/wikipedia/commons/thumb/2/20/Big_lake.jpg/3840px-Big_lake.jpg")
        XCTAssertEqual([big.width, big.height], [3840, 2160])
        XCTAssertEqual(big.title, "Big_lake")
        XCTAssertEqual(big.fileName, "wikimedia-1.jpg")
        XCTAssertNil(big.thumbnail.query)

        let small = result.items[1]  // already 4K: the original file
        XCTAssertEqual(small.full.absoluteString, "https://upload.wikimedia.org/wikipedia/commons/2/20/Small_lake.jpg")
        XCTAssertEqual(small.fileSize, 3192695)
    }

    func testWikimediaDecodeWithoutResults() throws {
        let json = #"{"batchcomplete":"","query":{"searchinfo":{"totalhits":0}}}"#
        let result = try Wikimedia.decode(Data(json.utf8), query: SearchQuery())
        XCTAssertTrue(result.items.isEmpty)
        XCTAssertNil(result.next)
    }

    func testBingArchiveKeeps4KEntriesNewestFirst() throws {
        let json = """
        [{"title":"Northern Cardinal","caption":null,"subtitle":null,"copyright":"© A","description":null,
          "date":"2010-01-01","bing_url":null,"url":"https://bing.npanuhin.me/US/en/2010-01-01.jpg"},
         {"title":"Guanaco, Patagonia","caption":"High plains drifter","copyright":"© B","description":"…",
          "date":"2023-12-09","bing_url":"https://bing.com/th?id=OHR.PatagoniaGuanaco_EN-US0251074250_UHD.jpg",
          "url":"https://bing.npanuhin.me/US/en/2023-12-09.jpg"},
         {"title":"Pokljuka, Slovenia","caption":null,"copyright":"© C","description":null,
          "date":"2026-12-16","bing_url":"https://bing.com/th?id=OHR.Pokljuka_EN-US7749486814_UHD.jpg",
          "url":"https://bing.npanuhin.me/US/en/2026-12-16.jpg"}]
        """
        let entries = try Bing.decodeArchive(Data(json.utf8))
        XCTAssertEqual(entries.map(\.date), ["2026-12-16", "2023-12-09"])

        let wallpaper = try XCTUnwrap(Bing.wallpaper(entries[1]))
        XCTAssertEqual(wallpaper.fileName, "bing-2023-12-09.jpg")
        XCTAssertEqual(wallpaper.title, "High plains drifter")
        XCTAssertEqual(wallpaper.credit, "Guanaco, Patagonia · © B")
        XCTAssertEqual(wallpaper.thumbnail.absoluteString,
                       "https://bing.com/th?id=OHR.PatagoniaGuanaco_EN-US0251074250_UHD.jpg&w=640&h=360&rs=1&c=4")
        XCTAssertEqual(Bing.wallpaper(entries[0])?.credit, "© C")
    }

    func testUnsplashDecodeFiltersBelow4K() throws {
        let json = """
        [{"id":"0","author":"Alejandro Escamilla","width":5000,"height":3333,
          "url":"https://unsplash.com/photos/yC-Yzbqy7PY","download_url":"https://picsum.photos/id/0/5000/3333"},
         {"id":"7","author":"Someone","width":2500,"height":1667,
          "url":"https://unsplash.com/photos/x","download_url":"https://picsum.photos/id/7/2500/1667"}]
        """
        let page = try Unsplash.decode(Data(json.utf8), query: SearchQuery(), page: 1)

        XCTAssertEqual(page.items.map(\.id), ["unsplash-0"])
        XCTAssertEqual(page.items[0].fileName, "unsplash-0.jpg")
        XCTAssertEqual(page.items[0].credit, "Alejandro Escamilla")
        XCTAssertNil(page.next)  // a short page is the last one
    }
}
