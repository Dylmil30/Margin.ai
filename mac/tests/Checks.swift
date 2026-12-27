import Cocoa
import WebKit

let suite = "local.margin.tests." + UUID().uuidString
let testDefaults = UserDefaults(suiteName: suite)!

@MainActor func runTests() async throws {
    var total = 0, failures = 0
    func check(_ name: String, _ passed: Bool) {
        total += 1
        if !passed { failures += 1; print("FAIL", name) }
    }
    var callbacks = Companion.LoadCallbacks()
    var sequence: [String] = []
    callbacks.add { sequence.append("pool") }
    callbacks.add { sequence.append("picker") }
    callbacks.take().forEach { $0() }
    callbacks.take().forEach { $0() }
    check("borrowed spare finishes both callbacks once",sequence == ["pool","picker"])
    check("source PID fallback",noteSourcePID(-1,fallback:123) == 123)
    check("unresolved PID",noteSourcePID(-1,fallback:-1) == nil)
    check("valid source PID",noteSourcePID(456,fallback:123) == 456)
    let folder = URL(fileURLWithPath: CommandLine.arguments[1])
    let d = testDefaults
    let legacy = WindowSize(width: 330, height: 290)
    legacy.save(d)
    check("legacy migration", NoteSizes.load(d).response == legacy)
    let pair = NoteSizes(empty: legacy, response: WindowSize(width: 450, height: 500))
    pair.save(d)
    let fresh = NoteSizes.load(UserDefaults(suiteName: suite)!)
    check("reopened picker sizes", fresh.empty == pair.empty && fresh.response == pair.response)
    var picker = Panel.Picker(area: CGRect(x:0,y:0,width:480,height:360), sizes: fresh)
    picker.displayed = CGSize(width:250,height:190)
    picker.record(picker.displayed)
    check("clipped preview keeps original",picker.sizes.empty == legacy)
    picker.record(CGSize(width:310,height:210))
    picker.response = true
    picker.record(CGSize(width:410,height:490))
    check("separate draft sizes",picker.sizes.empty.width == 310 && picker.sizes.response.height == 490)
    check("discard draft",NoteSizes.load(d).empty == legacy && NoteSizes.load(d).response == pair.response)
    check("opacity bounds", GlassOpacity.clamp(-1) == 0.10 && GlassOpacity.clamp(2) == 0.92 && GlassOpacity.clamp(0.66) == 0.66)
    let area = CGRect(x: -900, y: 20, width: 800, height: 600)
    let frame = CGRect(x: -600, y: 200, width: 300, height: 200)
    check("picker on secondary display", PickerGeometry.fit(.init(x: 0,y: 0,width: 2000,height: 1500), in: area) == area)
    for x in [frame.minX,frame.midX,frame.maxX] {
        for y in [frame.minY,frame.midY,frame.maxY] {
            let drag = EdgeDrag(CGPoint(x:x,y:y), frame:frame, picker:true)
            if x == frame.midX && y == frame.midY { check("interior",drag == nil); continue }
            let result = drag?.target(CGPoint(x: x+10,y: y+10), minimum: .init(width:220,height:180), maximum:area.size, area:area)
            check("picker edge \(x),\(y)", result?.minX == frame.minX + (x == frame.minX ? 10 : 0) &&
                  result?.maxX == frame.maxX + (x == frame.maxX ? 10 : 0) &&
                  result?.minY == frame.minY + (y == frame.minY ? 10 : 0) &&
                  result?.maxY == frame.maxY + (y == frame.maxY ? 10 : 0))
        }
    }
    var config = try CloudModels.make(["provider":"openai","model":"example"])
    do { try CloudModels.add(config,key:""); check("required credential",false) }
    catch { check("required credential",CloudModels.all().isEmpty) }
    do {
        _ = try await CloudModels.complete(config,system:"",prompt:"")
        check("missing key",false)
    } catch { check("missing key",error.localizedDescription.hasPrefix("model|") && error.localizedDescription.contains("Settings")) }
    for url in ["https://user@host.test/v1","https://host.test/v1?token","https://host.test/v1#fragment","http://host.test"] {
        check("reject unsafe endpoint", (try? CloudModels.make(["provider":"compatible","model":"example","baseURL":url])) == nil)
    }
    let dummy = UUID().uuidString
    check("generic provider error", CloudModels.httpFailure(418,model:config) == "model|example couldn't answer (418).")
    check("refused request explains itself", CloudModels.httpFailure(400,model:config).contains("too long"))
    func sent(_ provider: String) throws -> [String:Any] {
        let model = try CloudModels.make(["provider":provider,"model":"example","baseURL":"https://example.test/v1"])
        let request = try CloudModels.makeRequest(model,key:"",prompt:"p",system:"s",maxTokens:50)
        return try JSONSerialization.jsonObject(with:request.httpBody ?? Data()) as? [String:Any] ?? [:]
    }
    let openAI = try sent("openai"), compatible = try sent("compatible")
    check("OpenAI token limit name",openAI["max_completion_tokens"] as? Int == 50 && openAI["max_tokens"] == nil)
    check("compatible token limit name",compatible["max_tokens"] as? Int == 50 && compatible["max_completion_tokens"] == nil)
    check("cut answers noticed",
          CloudModels.reachedLimit(["delta":["stop_reason":"max_tokens"]],provider:"anthropic") &&
          CloudModels.reachedLimit(["choices":[["finish_reason":"length"]]],provider:"openai") &&
          CloudModels.reachedLimit(["candidates":[["finishReason":"MAX_TOKENS"]]],provider:"gemini") &&
          !CloudModels.reachedLimit(["choices":[["finish_reason":"stop"]]],provider:"openai"))
    let sorted = LocalModels.sort([["name":"llama3:latest"],["name":"big:120b-cloud"],["name":"far","remote_host":"https://ollama.com"],
                                   ["name":"mine","details":["family":"qwen3"]],["name":"cloudy-notes:latest"]])
    check("local models kept",sorted.usable == ["llama3:latest","cloudy-notes:latest"])
    check("left-out models have reasons",sorted.hidden.count == 3 && sorted.hidden.allSatisfy { !($0["reason"] ?? "").isEmpty })
    check("answer lengths",AnswerLength.normal.apply(studyInstructions) == studyInstructions &&
          AnswerLength.short.apply(studyInstructions).contains("60 words") && AnswerLength.detailed.apply(studyInstructions).contains("350 words"))

    KeyLayout.apply([0:"Q",12:"A",18:"&",41:"M"])
    check("shortcuts follow the letters",KeyLayout.codes["A"] == 12 && KeyLayout.codes["Q"] == 0 && KeyLayout.codes["M"] == 41)
    check("numbers keep their place",KeyLayout.codes["1"] == 18)
    check("page layout map",KeyLayout.page["KeyQ"] == "A" && KeyLayout.page["Semicolon"] == "M")
    KeyLayout.apply([:])

    // Notes: two windows, and a damaged file.
    let notesFolder = folder.appendingPathComponent("notes-" + UUID().uuidString)
    let library = Library(file:notesFolder.appendingPathComponent("notes.json"))
    func rejection(_ text: String, delete: Bool = false) -> String {
        do { try library.update(text,delete:delete); return "" } catch { return error.localizedDescription }
    }
    check("first save",rejection(#"{"id":"a","items":[]}"#).isEmpty)
    check("second save",rejection(#"{"id":"a","revision":1,"items":[]}"#).isEmpty)
    let conflict = rejection(#"{"id":"a","revision":1,"items":[]}"#)
    check("conflict carries the saved note",conflict.hasPrefix("conflict|") && conflict.contains(#""revision":2"#))
    check("deleted elsewhere",rejection(#"{"id":"b","revision":4,"items":[]}"#).hasPrefix("deleted|"))
    try Data("[{\"id\":\"a\",".utf8).write(to:library.file)
    let recovered = try library.load()
    let kept = try FileManager.default.contentsOfDirectory(atPath:notesFolder.path).filter { $0.hasPrefix("notes-damaged-") }
    check("damaged file goes back to the daily copy",recovered.first?["id"] as? String == "a" && kept.count == 1 && Library.notice.contains("daily copy"))
    check("saving works again",rejection(#"{"id":"c","items":[]}"#).isEmpty)
    check("delete",rejection(#"{"id":"c","revision":1,"items":[]}"#,delete:true).isEmpty)
    let copy = try String(contentsOf:library.backup,encoding:.utf8)
    check("deleted note leaves the daily copy",!copy.contains(#""c""#))
    Library.notice = ""
    check("provider credential error",CloudModels.httpFailure(401,model:config).contains("Settings"))
    try CloudModels.add(config,key:dummy)
    check("fake vault lookup", CloudModels.key(for:config.id) == dummy && CloudModels.all() == [config])
    check("no secret in config", d.data(forKey:CloudModels.storeKey)?.range(of:Data(dummy.utf8)) == nil)
    config.provider = "compatible"
    config.baseURL = "https://example.test/v1"
    try CloudModels.add(config,key:"")
    check("keyless replacement forgets old secret",CloudModels.key(for:config.id) == nil)
    CloudModels.defaultChoice = "cloud:" + config.id
    try CloudModels.remove(config.id)
    check("remove clears default",CloudModels.defaultChoice.isEmpty && CloudModels.all().isEmpty)

    var dream: Dreaming!
    var action = ""
    dream = Dreaming(folder:folder,defaults:d) {
        if action == "reset" { dream.reset() }
        if action == "edit" { dream.save("manual") }
        if action == "offline" { throw failure("offline") }
        return "- Use examples"
    }
    let now = Date().timeIntervalSince1970
    let old = [8,31].map { ["kind":"followup","t":now-Double($0)*86400,"phrasing":"old"] as [String:Any] }
    try JSONSerialization.data(withJSONObject:old).write(to:dream.signalsFile)
    check("expire on read",dream.signals().count == 1 && dream.signals().first?["phrasing"] == nil)
    dream.reset()
    let sample = #"{"kind":"ask","answer":"excluded","asks":["example","unknown"]}"#
    dream.log(sample)
    check("signal allowlist",dream.signals().first?["answer"] == nil && dream.signals().first?["asks"] as? [String] == ["example"])
    dream.enabled = false
    check("disabled dream",await dream.dream() == false && dream.signals().count == 1)
    dream.enabled = true
    for scenario in ["offline","edit","reset","success"] {
        dream.reset(); dream.log(sample); action = scenario
        let ok = await dream.dream()
        switch action {
        case "offline": check(action,!ok && dream.signals().count == 1 && dream.profile.isEmpty)
        case "edit": check(action,!ok && dream.profile == "manual" && dream.signals().count == 1)
        case "reset": check(action,!ok && dream.record.isEmpty && dream.signals().isEmpty)
        default: check(action,ok && dream.profile == "- Use examples" && dream.signals().isEmpty)
        }
    }
    for _ in 0..<5 { dream.log(sample) }
    check("daily limit",!dream.eligible(busy:false,idle:181))
    dream.reset()
    for _ in 0..<4 { dream.log(sample) }
    check("minimum signal count",!dream.eligible(busy:false,idle:181))
    dream.log(sample)
    check("idle threshold",!dream.eligible(busy:false,idle:179) && dream.eligible(busy:false,idle:180))
    check("busy gate",!dream.eligible(busy:true,idle:200))
    action = "offline"
    _ = await dream.dream()
    check("failed cycle cooldown",!dream.eligible(busy:false,idle:200))
    let icon = Process()
    icon.executableURL = folder.appendingPathComponent("icon")
    icon.standardOutput = FileHandle.nullDevice
    icon.standardError = FileHandle.nullDevice
    try icon.run(); icon.waitUntilExit()
    check("failed icon conversion exits nonzero",icon.terminationStatus == 1)

    let configWeb = WKWebViewConfiguration()
    configWeb.websiteDataStore = .nonPersistent()
    configWeb.userContentController.addUserScript(WKUserScript(
        source:try String(contentsOfFile:"vendor/katex.min.js",encoding:.utf8),injectionTime:.atDocumentStart,forMainFrameOnly:true))
    let web = WKWebView(frame:CGRect(x:0,y:0,width:480,height:360),configuration:configWeb)
    let html = try String(contentsOfFile:"index.html",encoding:.utf8)
    let mock = try String(contentsOfFile:"tests/Bridge.js",encoding:.utf8)
    web.loadHTMLString(html.replacingOccurrences(of:"<script>",with:"<script>\n"+mock+"\n"),baseURL:URL(string:"https://margin.test/"))
    for _ in 0..<300 where web.isLoading { try await Task.sleep(for:.milliseconds(20)) }
    let body = try String(contentsOfFile:"tests/Page.js",encoding:.utf8)
    let result = try await web.callAsyncJavaScript(body,arguments:["version":PickerBridge.version,"command":PickerBridge.open],in:nil,contentWorld:.page)
    guard let rows = result as? [String:Bool], !rows.isEmpty else { throw failure("Missing page test results") }
    for (name, passed) in rows.sorted(by: { $0.key < $1.key }) { check(name,passed) }
    testDefaults.removePersistentDomain(forName:suite)
    print("\(total - failures)/\(total) passed, \(failures) failed")
    exit(failures == 0 ? 0 : 1)
}
