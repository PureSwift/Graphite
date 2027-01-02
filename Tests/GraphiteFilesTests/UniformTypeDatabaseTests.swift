import Testing
@testable import GraphiteFiles

// Expected values were read through UTType's public interface on macOS 27.

private let database = UniformTypeDatabase()

private func identifier(extension tag: String, conformingTo type: String? = "public.data") -> String? {
    database.type(tag: tag, tagClass: UniformTypeTagClass.filenameExtension, conformingTo: type)?.identifier
}

@Suite struct SystemTypeTests {
    @Test func everyTypeConformsToDeclaredTypesBeforeIt() {
        var seen: Set<String> = []
        for record in uniformSystemTypes {
            for parent in record.conformsTo { #expect(seen.contains(parent), "\(record.identifier): \(parent)") }
            #expect(seen.insert(record.identifier).inserted, "\(record.identifier) twice")
        }
    }

    @Test func supertypesAreFollowedAllTheWay() throws {
        let bundle = try #require(database.type("com.apple.application-bundle"))
        #expect(Set(database.supertypes(of: bundle).map(\.identifier)) == [
            "com.apple.application", "com.apple.bundle", "com.apple.localizable-name-bundle", "com.apple.package",
            "public.directory", "public.executable", "public.item"])
    }

    @Test func aTypeConformsToItselfButIsNotItsOwnSubtype() throws {
        let text = try #require(database.type("PUBLIC.text"))
        #expect(text.identifier == "public.text")
        #expect(database.conforms(text, to: "public.TEXT"))
        #expect(!database.isSubtype(text, of: "public.text"))
        #expect(database.isSubtype(text, of: "public.data"))
        #expect(!database.conforms(text, to: "public.plain-text"))
    }

    @Test func publicTypes() {
        #expect(database.type("public.text")?.isPublic == true)
        #expect(database.type("com.adobe.pdf")?.isPublic == false)
        #expect(database.type("com.adobe.pdf")?.preferredMIMEType == "application/pdf")
    }
}

@Suite struct TagTests {
    @Test func aTagLeadsToThePreferredType() {
        #expect(identifier(extension: "TXT") == "public.plain-text")
        #expect(identifier(extension: "mp4") == "public.mpeg-4")
        #expect(identifier(extension: "plist") == "com.apple.property-list")
        #expect(database.type(tag: "IMAGE/PNG", tagClass: UniformTypeTagClass.mimeType, conformingTo: nil)?.identifier == "public.png")
        #expect(database.type(tag: "TEXT", tagClass: UniformTypeTagClass.osType, conformingTo: nil)?.identifier == "com.apple.traditional-mac-plain-text")
    }

    @Test func theConformingTypeChoosesBetweenTypes() {
        #expect(identifier(extension: "app") == "com.apple.application-file")
        #expect(identifier(extension: "app", conformingTo: "public.directory") == "com.apple.application-bundle")
        #expect(identifier(extension: "rtfd", conformingTo: "com.apple.package") == "com.apple.rtfd")
        #expect(identifier(extension: "rtfd")?.hasPrefix("dyn.") == true)
    }

    @Test(arguments: ["", ".txt", "a.b", "tar.gz", "a/b"]) func notAnExtension(_ tag: String) {
        #expect(identifier(extension: tag) == nil)
    }

    @Test(arguments: ["", "garbage"]) func notAMIMEType(_ tag: String) {
        #expect(database.type(tag: tag, tagClass: UniformTypeTagClass.mimeType, conformingTo: nil) == nil)
    }

    @Test func everyTypeWithATag() {
        #expect(database.types(tag: "mp4", tagClass: UniformTypeTagClass.filenameExtension, conformingTo: nil).map(\.identifier)
            == ["public.mpeg-4", "public.mpeg-4-audio"])
        #expect(database.types(tag: "", tagClass: UniformTypeTagClass.filenameExtension, conformingTo: nil).isEmpty)
        #expect(database.types(tag: "zzqq", tagClass: UniformTypeTagClass.filenameExtension, conformingTo: nil).map(\.identifier) == ["dyn.age81y8xvse"])
    }
}

@Suite struct IdentifierTests {
    @Test(arguments: ["", "a", "not valid!", "com.example_x", "-a.b", "é.b", "dyn.", "com.example.nope"]) func unknown(_ identifier: String) {
        #expect(database.type(identifier) == nil)
    }

    @Test func undeclaredTypesAreGivenWhenAskedFor() throws {
        let type = try #require(database.type("com.example.nope", allowUndeclared: true))
        #expect(!type.isDeclared && !type.isDynamic && database.supertypes(of: type).isEmpty)
        for identifier in ["", "a", "not valid!", "com.example_x", "-a.b"] { #expect(database.type(identifier, allowUndeclared: true) == nil) }
    }

    @Test func undeclaredConstantTypesConformToNothing() {
        let type = database.constantType("com.example.nope")
        #expect(type.isDeclared && !type.isDynamic && database.supertypes(of: type).isEmpty)
        #expect(database.constantType("public.text").description == "text")
    }

    @Test func debugSummary() {
        #expect(database.type("public.text")?.debugSummary == "public.text (not dynamic, declared)")
        #expect(database.type("dyn.age81y8xvse")?.debugSummary == "dyn.age81y8xvse (dynamic, not declared)")
    }
}

@Suite struct UniformTypeDynamicIdentifierTests {
    @Test(arguments: [
        ("zzqq", UniformTypeTagClass.filenameExtension, "public.data", "dyn.ah62d4rv4ge81y8xvse"),
        ("a1", UniformTypeTagClass.filenameExtension, "public.data", "dyn.ah62d4rv4ge80cqk"),
        ("zzqq", UniformTypeTagClass.filenameExtension, "public.image", "dyn.ah62d4uv4ge81y8xvse"),
        ("zzqq", UniformTypeTagClass.filenameExtension, "public.directory", "dyn.ah62d4vm4ge81y8xvse"),
        ("zzqq", UniformTypeTagClass.filenameExtension, "public.plain-text", "dyn.ah62d4sb4ge81y8xvse"),
        ("zzqq", UniformTypeTagClass.filenameExtension, "public.archive", "dyn.ah62d46dzqm0gw23sqf3gg4dms3wxyqm7tm7hc6k"),
        ("application/x-zzqq", UniformTypeTagClass.mimeType, "public.data", "dyn.ah62d4rv4gq80c6durvy0g2pyrf106p52fz7hy6pv"),
        ("text/html; charset=utf-8", UniformTypeTagClass.mimeType, "public.data", "dyn.ah62d4rv4gq81k3p2su10u7drru7wa25kqf3hg3pypu81n7dgfy6a"),
        ("zZ9q", UniformTypeTagClass.osType, nil, "dyn.agk81y0v3se"),
        ("MyPB", UniformTypeTagClass.pasteboardType, nil, "dyn.agu8y48nukk"),
        ("zzqq", "com.example.tag", nil, "dyn.aqr104pxftbu046dqqy1hk2phhz7hy6pv"),
    ] as [(String, String, String?, String)])
    func dynamicIdentifiersMatchTheSystem(tag: String, tagClass: String, type: String?, identifier: String) throws {
        let made = try #require(database.type(tag: tag, tagClass: tagClass, conformingTo: type))
        #expect(made.identifier == identifier)
        #expect(made.isDynamic && !made.isDeclared && !made.isPublic)
        #expect(database.type(identifier) == made)
    }

    @Test(arguments: ["a:b", "a=b", "a,b", "a\\b", "é", "a?b"]) func tagsWithSeparatorsAreReadBack(_ tag: String) throws {
        let made = try #require(database.type(tag: tag, tagClass: UniformTypeTagClass.osType, conformingTo: nil))
        #expect(database.type(made.identifier)?.tags == [UniformTypeTagClass.osType: [tag]])
    }

    @Test(arguments: ["dyn.zzz", "dyn.a", "dyn.b", "DYN.AGE81Y8XVSE"]) func identifiersWithoutATag(_ identifier: String) throws {
        let type = try #require(database.type(identifier))
        #expect(type.isDynamic && type.tags.isEmpty && type.conformsTo.isEmpty)
    }
}

@Suite struct FileNameTests {
    @Test(arguments: [
        ("public.plain-text", "a", "txt"), ("public.plain-text", "a.txt", nil), ("public.plain-text", "a.TXT", nil),
        ("public.plain-text", "a.c", nil), ("public.plain-text", "a.png", "txt"), ("public.plain-text", "a.", "txt"),
        ("public.plain-text", "b/a", "txt"), ("public.html", "a.htm", nil), ("public.xml", "a.svg", nil),
        ("public.data", "a", nil), ("public.image", "a.txt", nil), ("com.apple.application-bundle", "a.app", nil),
        ("dyn.ah62d4rv4ge81y8xvse", "a.txt", "zzqq"),
    ] as [(String, String, String?)])
    func extensionToAppend(type: String, name: String, expected: String?) throws {
        #expect(database.extensionToAppend(to: name, for: try #require(database.type(type))) == expected)
    }
}

@Suite struct DeclarationTests {
    @Test func aProgramsTypesJoinTheSystems() throws {
        var database = UniformTypeDatabase()
        database.declare([
            UniformType(identifier: "com.example.note", conformsTo: ["public.plain-text"],
                        tags: [UniformTypeTagClass.filenameExtension: ["note", "nt"], UniformTypeTagClass.mimeType: ["text/x-note"]],
                        description: "Note", version: 3, referenceURL: "https://example.com"),
            UniformType(identifier: "public.text", description: "mine"),
        ])
        let note = try #require(database.type(tag: "nt", tagClass: UniformTypeTagClass.filenameExtension, conformingTo: "public.data"))
        #expect(note.identifier == "com.example.note" && note.version == 3 && note.referenceURL == "https://example.com")
        #expect(note.preferredFilenameExtension == "note" && note.preferredMIMEType == "text/x-note")
        #expect(database.conforms(note, to: "public.data"))
        #expect(database.type("public.text")?.description == "text")
    }
}

// The answers of UTTypeEqual, UTTypeConformsTo, UTTypeCopyPreferredTagWithClass
// and UTTypeCreatePreferredIdentifierForTag on macOS 27.0.1.
@Suite struct IdentifierTextTests {
    private let dynamic = "dyn.age81c6p4tk", dynamicData = "dyn.ah62d4rv4ge81c6p4tk"

    @Test func equality() {
        #expect(database.areEqual("public.text", "public.text"))
        #expect(database.areEqual("public.text", "PUBLIC.TEXT"))
        #expect(!database.areEqual("public.text", "public.data"))
        #expect(database.areEqual("com.example.none", "COM.example.none"))
        #expect(database.areEqual(dynamic, dynamic))
        #expect(!database.areEqual(dynamic, dynamicData))
    }

    @Test func conformance() {
        #expect(database.conforms(identifier: "public.plain-text", to: "public.text"))
        #expect(!database.conforms(identifier: "public.text", to: "public.plain-text"))
        #expect(database.conforms(identifier: "public.text", to: "public.text"))
        #expect(database.conforms(identifier: "PUBLIC.plain-text", to: "Public.Text"))
        #expect(database.conforms(identifier: "public.plain-text", to: "public.item"))
        #expect(database.conforms(identifier: "public.plain-text", to: "public.content"))
        #expect(database.conforms(identifier: "com.example.none", to: "com.example.none"))
        #expect(!database.conforms(identifier: "com.example.none", to: "public.data"))
        #expect(database.conforms(identifier: dynamicData, to: "public.data"))
        #expect(database.conforms(identifier: dynamicData, to: "public.item"))
        #expect(!database.conforms(identifier: dynamic, to: "public.data"))
        #expect(database.conforms(identifier: dynamic, to: dynamic))
    }

    @Test func preferredTags() {
        #expect(database.preferredTag(of: "public.plain-text", tagClass: UniformTypeTagClass.filenameExtension) == "txt")
        #expect(database.preferredTag(of: "Public.Plain-Text", tagClass: UniformTypeTagClass.filenameExtension) == "txt")
        #expect(database.preferredTag(of: "public.plain-text", tagClass: UniformTypeTagClass.mimeType) == "text/plain")
        #expect(database.preferredTag(of: "public.plain-text", tagClass: UniformTypeTagClass.osType) == nil)
        #expect(database.preferredTag(of: "public.data", tagClass: UniformTypeTagClass.filenameExtension) == nil)
        #expect(database.preferredTag(of: "com.example.none", tagClass: UniformTypeTagClass.filenameExtension) == nil)
        #expect(database.preferredTag(of: dynamic, tagClass: UniformTypeTagClass.filenameExtension) == "qqzz")
        #expect(database.preferredTag(of: dynamic, tagClass: UniformTypeTagClass.mimeType) == nil)
    }

    @Test func identifiersForTags() {
        func identifiers(_ tag: String, _ tagClass: String, _ type: String? = nil) -> [String] {
            database.types(tag: tag, tagClass: tagClass, conformingTo: type).map(\.identifier)
        }
        #expect(identifiers("TXT", UniformTypeTagClass.filenameExtension) == ["public.plain-text"])
        #expect(identifiers("qqzz", UniformTypeTagClass.filenameExtension) == [dynamic])
        #expect(identifiers("qqzz", UniformTypeTagClass.filenameExtension, "public.data") == [dynamicData])
        #expect(identifiers("txt", UniformTypeTagClass.filenameExtension, "public.directory") == ["dyn.ah62d4vm4ge81k8dy"])
        #expect(identifiers("text/plain", UniformTypeTagClass.mimeType) == ["public.plain-text"])
        #expect(identifiers("TEXT", UniformTypeTagClass.osType) == ["com.apple.traditional-mac-plain-text"])
        #expect(identifiers("text", UniformTypeTagClass.osType) == ["dyn.agk81k3p2su"])
        #expect(identifiers("abc", "my.class") == ["dyn.arz6w625qqf31gtpbqmvu"])
        #expect(identifiers("plist", UniformTypeTagClass.filenameExtension) == [
            "com.apple.property-list", "com.apple.xml-property-list", "com.apple.binary-property-list", "com.apple.ascii-property-list"])
    }
}
