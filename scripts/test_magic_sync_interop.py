"""Bidirectional Swift <-> JS crypto/sync interop + PWA UI checks via Playwright Chromium."""
import json
import shutil
import subprocess
import tempfile
import zlib
from pathlib import Path
from playwright.sync_api import sync_playwright

REPO = Path(__file__).resolve().parents[1]
DOCS = REPO / "docs"

def run_swift_fixture(env_extra: dict[str, str]) -> None:
    env_flags = []
    for k, v in env_extra.items():
        env_flags += ["-e", f"{k}={v}"]
    cmd = [
        "docker", "run", "--rm",
        "-v", f"{REPO}:/w",
        "-w", "/w",
        *env_flags,
        "swift:6.0",
        "swift", "test", "--package-path", "Packages/DailyReadingCore",
        "--filter", "verifyInteropFixtureHook",
    ]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        print(res.stdout)
        print(res.stderr)
        raise RuntimeError(f"Swift fixture hook failed ({res.returncode})")

def main() -> None:
    with tempfile.TemporaryDirectory(dir=REPO) as tmp:
        tmp_path = Path(tmp)
        rel_dir = tmp_path.relative_to(REPO)
        swift_out_container = f"/w/{rel_dir}/swift_to_js.json"
        js_in_container = f"/w/{rel_dir}/js_to_swift.json"
        swift_out_host = tmp_path / "swift_to_js.json"
        js_in_host = tmp_path / "js_to_swift.json"

        print("1. Generating Swift crypto/event/delta fixture...")
        run_swift_fixture({"MAGIC_INTEROP_OUT": swift_out_container})
        fx = json.loads(swift_out_host.read_text(encoding="utf-8"))

        exe = shutil.which("chromium") or shutil.which("google-chrome")
        with sync_playwright() as pw:
            browser = pw.chromium.launch(headless=True, **({"executable_path": exe} if exe else {}))
            page = browser.new_page(service_workers="block", viewport={"width": 390, "height": 844})
            page.set_default_timeout(5000)
            errors = []
            page.on("pageerror", lambda e: errors.append(str(e)))
            captured_requests = []
            tts_mock = {"mode": "ok"}
            def route_handler(r):
                url = r.request.url
                if url.startswith("https://fixture.invalid/"):
                    r.fulfill(path=DOCS / url.split("/")[-1])
                    return
                if "generativelanguage.googleapis.com" in url:
                    captured_requests.append({
                        "url": url,
                        "method": r.request.method,
                        "api_key": r.request.headers.get("x-goog-api-key", ""),
                        "auth": r.request.headers.get("authorization", ""),
                    })
                    wav_b64 = "UklGRigAAABXQVZFZm10IBIAAAABAAEARKwAAIhYAQACABAAAABkYXRhAgAAAAEA"
                    if "tts:generateContent" in url:
                        if tts_mock["mode"] == "all_403":
                            r.fulfill(
                                status=403,
                                content_type="application/json",
                                body=json.dumps({"error": {"message": "Free tier TTS disabled"}}),
                            )
                            return
                        if tts_mock["mode"] == "fallback_429" and "gemini-3.8-flash-tts:" in url:
                            r.fulfill(
                                status=429,
                                content_type="application/json",
                                body=json.dumps({"error": {"message": "Quota exceeded"}}),
                            )
                            return
                        r.fulfill(
                            status=200,
                            content_type="application/json",
                            body=json.dumps({
                                "candidates": [{"content": {"parts": [{"inlineData": {"mimeType": "audio/wav", "data": wav_b64}}]}}]
                            }),
                        )
                        return
                    if ":generateContent" in url:
                        r.fulfill(
                            status=200,
                            content_type="application/json",
                            body=json.dumps({
                                "candidates": [{"content": {"parts": [{"text": "Mock Gemini seminar response."}]}}]
                            }),
                        )
                        return
                    if "/voices" in url:
                        r.fulfill(status=200, content_type="application/json", body=json.dumps({"voices": []}))
                        return
                r.abort()

            page.route("**/*", route_handler)
            page.goto("https://fixture.invalid/index.html")
            page.wait_for_function("() => Boolean(state.envelope && state.envelope.readings && state.envelope.readings.length > 0)", timeout=5000)

            print("2. Verifying Swift -> JS key derivation, BIP-340 verify, AES-256-GCM decrypt & delta unpack...")
            js_res = page.evaluate("""async (fx) => {
              if (JSON.stringify(MagicVaultJS.DEFAULT_RELAYS) !== JSON.stringify(fx.defaultRelays)) {
                throw new Error('DEFAULT_RELAYS mismatch between Swift and JS');
              }
              const keys = await MagicVaultJS.deriveMagicVaultKeys(fx.vaultSecret);
              if (keys.nostrPubKeyHex !== fx.pubKeyHex) throw new Error('pubKeyHex mismatch');
              if (keys.persistentLanToken !== fx.persistentLanToken) throw new Error('lanToken mismatch');

              const ch = await MagicVaultJS.derivePairingChannel(fx.pairCode, fx.pairBucket);
              if (ch.pubKeyHex !== fx.pairPubKeyHex) throw new Error('pairPubKeyHex mismatch');
              if (ch.dTag !== fx.pairDTag) throw new Error('pairDTag mismatch');

              const vaultEvt = JSON.parse(fx.vaultEventJSON);
              if (!(await MagicVaultJS.verifyEvent(vaultEvt))) throw new Error('Swift vaultEvent failed JS BIP-340 verify');
              const delta = await MagicVaultJS.openDelta(vaultEvt.content, keys);
              const unpacked = MagicVaultJS.unpackCompactDelta(delta, state.envelope);
              const day3 = unpacked.envelope.readings.find(r => r.dayNumber === 3);
              if (!day3.completed || day3.score !== 2 || day3.personalReflection !== 'Cross-language Swift to JS reflection.') {
                throw new Error('Delta day3 mismatch');
              }
              if (!delta.aiConfig || delta.aiConfig.apiKey !== 'AIzaSyInteropSwiftToJSKey0123456789') {
                throw new Error('SyncedAIConfig mismatch');
              }
              if (delta.aiConfig.provider !== 'google_gemini') {
                throw new Error('Expected raw Swift provider google_gemini, got ' + delta.aiConfig.provider);
              }
              // Apply Swift's raw snake_case SyncedAIConfig and confirm normalization
              const applied = applyRemoteAIConfigIfNewer(delta.aiConfig);
              if (!applied) throw new Error('applyRemoteAIConfigIfNewer returned false for Swift fixture');
              if (state.aiConfig.provider !== 'googleGemini') {
                throw new Error('Expected normalized provider googleGemini, got ' + state.aiConfig.provider);
              }
              if (state.aiConfig.endpointURL !== 'https://generativelanguage.googleapis.com') {
                throw new Error('Expected stripped Gemini endpointURL, got ' + state.aiConfig.endpointURL);
              }
              if (!isGeminiProviderJS()) throw new Error('isGeminiProviderJS() returned false after Swift sync');

              const pairEvt = JSON.parse(fx.pairEventJSON);
              if (!(await MagicVaultJS.verifyEvent(pairEvt))) throw new Error('Swift pairEvent failed JS BIP-340 verify');
              const bundlePlain = await MagicVaultJS.aesGcmOpenBase64(pairEvt.content, ch.aesKey);
              const bundle = JSON.parse(new TextDecoder().decode(bundlePlain));
              if (bundle.vaultSecret !== fx.vaultSecret) throw new Error('Pairing bundle secret mismatch');

              // Verify JS -> Swift event & 0x00 compact delta
              const outEnv = JSON.parse(JSON.stringify(state.envelope));
              outEnv.deviceLabel = 'JSBrowser';
              const d3 = outEnv.readings.find(r => r.dayNumber === 3);
              d3.completed = true;
              d3.score = 3;
              d3.personalReflection = 'JS to Swift round-trip!';
              const outAI = {
                provider: 'googleGemini',
                endpointURL: 'https://generativelanguage.googleapis.com/v1beta',
                modelName: 'gemini-4-hydrogen',
                apiKey: 'AIzaSyInteropJSToSwiftKey0123456789',
                enableGoogleSearchGrounding: true,
                updatedAtISO: '2026-12-26T12:05:00.000Z'
              };
              const outDelta = MagicVaultJS.packCompactDelta(outEnv, outAI);
              const sealed = await MagicVaultJS.sealDelta(outDelta, keys);
              const jsEvt = await MagicVaultJS.signAndBuildEvent(keys.nostrPrivKey, 30078, [['d', MagicVaultJS.VAULT_DTAG]], sealed, 1766800500);

              // Also test raw-deflate (0x01) framing matching Apple COMPRESSION_ZLIB (RFC 1951 wbits=-15)
              const bigText = JSON.stringify({ pad: 'Shakespeare '.repeat(2200) });
              const bigBytes = new TextEncoder().encode(bigText);
              const framed = await MagicVaultJS.framePayload(bigBytes);
              const unframed = await MagicVaultJS.unframePayload(framed);
              if (new TextDecoder().decode(unframed) !== bigText) throw new Error('framePayload round-trip failed');

              // Test AI key auto-detection
              const dG = MagicVaultJS.detectAIKey('KEY=\"AIzaSyABCDEFGHIJKLMNOPQRSTUVWXYZ123\"');
              const dQ = MagicVaultJS.detectAIKey('gsk_1234567890abcdefghijkl');
              const dO = MagicVaultJS.detectAIKey('sk-proj-1234567890abcdefghijkl');
              const dBad = MagicVaultJS.detectAIKey('sk-ant-1234567890abcdefghijkl');
              if (dG?.provider !== 'googleGemini' || dQ?.modelName !== 'openai/gpt-oss-120b' || dO?.modelName !== 'gpt-4.1-mini' || dBad !== null) {
                throw new Error('detectAIKey mismatch');
              }

              return {
                jsEventJSON: JSON.stringify(jsEvt),
                framedFlag: framed[0],
                framedHex: MagicVaultJS.hexEncode(framed.subarray(1)),
                bigTextLen: bigBytes.length
              };
            }""", fx)

            # Verify deflate-raw matches Python zlib wbits=-15 (same as Apple COMPRESSION_ZLIB)
            if js_res["framedFlag"] == 1:
                inflated = zlib.decompress(bytes.fromhex(js_res["framedHex"]), wbits=-15)
                assert len(inflated) == js_res["bigTextLen"]
                print("   PASS raw-deflate (0x01) matches RFC 1951 / Apple COMPRESSION_ZLIB")

            js_in_host.write_text(json.dumps({
                "vaultSecret": fx["vaultSecret"],
                "jsEventJSON": js_res["jsEventJSON"],
            }), encoding="utf-8")

            print("3. Verifying IndexedDB encrypted AI key persistence & google_gemini auto-heal across reload...")
            page.evaluate("""async (secret) => {
              state.magicVault.vaultSecret = secret;
              state.magicVault.syncAIConfig = true;
              // Simulate an already-synced v1.0.40 iPhone with corrupted snake_case provider + /v1beta endpoint
              state.aiConfig.provider = 'google_gemini';
              state.aiConfig.endpointURL = 'https://generativelanguage.googleapis.com/v1beta';
              state.aiConfig.modelName = 'gemini-4-hydrogen';
              state.aiConfig.apiKey = 'AIzaSySecretPersistenceTest987654321';
              saveAIConfig(false);
              await persistEncryptedAIConfigAsync(false);
            }""", fx["vaultSecret"])
            ls_raw = page.evaluate("() => localStorage.getItem(AI_CFG_KEY) || ''")
            assert "AIzaSySecretPersistenceTest987654321" not in ls_raw, "API key leaked into localStorage!"
            page.evaluate("() => sessionStorage.clear()")
            page.reload()
            page.wait_for_function("() => state.aiConfig && state.aiConfig.apiKey === 'AIzaSySecretPersistenceTest987654321'", timeout=5000)
            healed = page.evaluate("() => ({ apiKey: state.aiConfig.apiKey, provider: state.aiConfig.provider, endpointURL: state.aiConfig.endpointURL, isGemini: isGeminiProviderJS() })")
            assert healed["apiKey"] == "AIzaSySecretPersistenceTest987654321", healed
            assert healed["provider"] == "googleGemini", healed
            assert healed["endpointURL"] == "https://generativelanguage.googleapis.com", healed
            assert healed["isGemini"] is True, healed
            print("   PASS auto-healed google_gemini -> googleGemini & restored encrypted IndexedDB key with zero localStorage leak")

            print("3b. Verifying AI Tutor hits Gemini :generateContent (with x-goog-api-key) and NOT OpenAI...")
            captured_requests.clear()
            page.evaluate("""async () => {
              await sendSeminarMessage(3, 'Test close read');
            }""")
            tutor_reqs = [req for req in captured_requests if "gemini-4-hydrogen:generateContent" in req["url"]]
            assert len(tutor_reqs) == 1, f"Expected Gemini tutor request, got {captured_requests}"
            assert tutor_reqs[0]["api_key"] == "AIzaSySecretPersistenceTest987654321", tutor_reqs[0]
            assert not tutor_reqs[0]["auth"], f"Unexpected Authorization header: {tutor_reqs[0]}"
            assert page.evaluate("() => (state.envelope.seminarHistoryByDay['3'] || []).some(t => t.text === 'Mock Gemini seminar response.')")
            print("   PASS AI Tutor routed to Gemini native :generateContent with x-goog-api-key")

            print("3c. Verifying Studio Voice hits gemini-3.8-flash-tts & preserves WAV on iOS NotAllowedError...")
            captured_requests.clear()
            audio_res = page.evaluate("""async () => {
              const origPlay = HTMLMediaElement.prototype.play;
              let playCalls = 0;
              HTMLMediaElement.prototype.play = function() {
                playCalls += 1;
                if (playCalls === 1) return Promise.resolve(); // silent unlock succeeds
                const err = new DOMException('play() failed because the user did not interact', 'NotAllowedError');
                return Promise.reject(err); // simulate expired gesture after await
              };
              try {
                const entry = state.envelope.readings.find(r => r.dayNumber === 3);
                await startNarration(entry);
                return {
                  playCalls,
                  audioUsingFallback: state.audioUsingFallback,
                  audioPaused: state.audioPaused,
                  isSpeaking: state.isSpeaking,
                  hasAudioEl: Boolean(state.audioEl),
                  audioError: state.audioError,
                  sameUnlocked: Boolean(state.audioEl && state.audioEl === state.unlockedAudioEl)
                };
              } finally {
                HTMLMediaElement.prototype.play = origPlay;
              }
            }""")
            tts_reqs = [req for req in captured_requests if "gemini-3.8-flash-tts:generateContent" in req["url"]]
            assert len(tts_reqs) == 1, f"Expected Gemini TTS request, got {captured_requests}"
            assert tts_reqs[0]["api_key"] == "AIzaSySecretPersistenceTest987654321", tts_reqs[0]
            assert audio_res["playCalls"] == 2, audio_res
            assert audio_res["sameUnlocked"] is True, audio_res
            assert audio_res["audioUsingFallback"] is False, audio_res
            assert audio_res["audioPaused"] is True, audio_res
            assert audio_res["isSpeaking"] is False, audio_res
            assert audio_res["hasAudioEl"] is True, audio_res
            assert audio_res["audioError"] == "", audio_res
            print("   PASS Studio Voice used unlocked element and preserved WAV on NotAllowedError")

            print("3d. Verifying TTS 429 fallback chain -> gemini-3.8-flash-lite-tts...")
            tts_mock["mode"] = "fallback_429"
            captured_requests.clear()
            fb_res = page.evaluate("""async () => {
              state.ttsCache = {};
              state.lastTTSModelUsed = '';
              const entry = state.envelope.readings.find(r => r.dayNumber === 4);
              const blobURL = await fetchGeminiTTSBlobURL(entry, 'Charon');
              return { blobURL, modelUsed: state.lastTTSModelUsed };
            }""")
            assert fb_res["blobURL"].startswith("blob:"), fb_res
            assert fb_res["modelUsed"] == "gemini-3.8-flash-lite-tts", fb_res
            assert any("gemini-3.8-flash-tts:generateContent" in r["url"] for r in captured_requests)
            assert any("gemini-3.8-flash-lite-tts:generateContent" in r["url"] for r in captured_requests)
            print("   PASS TTS automatically fell back from 3.8-flash-tts (429) to 3.8-flash-lite-tts")

            print("3e. Verifying iPad Book Pages audioDock surfaces HTTP 403 error + Retry + Test AI...")
            tts_mock["mode"] = "all_403"
            page.set_viewport_size({"width": 820, "height": 1180})
            dock_text = page.evaluate("""async () => {
              state.ttsCache = {};
              state.envelope.preferences.layoutMode = 'Book Pages';
              state.tab = 'reader';
              state.readerSubTab = 'passage';
              const entry = state.envelope.readings.find(r => r.dayNumber === 5);
              state.selectedDay = 5;
              await startNarration(entry);
              render();
              return document.getElementById('audioDock')?.innerText || '';
            }""")
            assert "Device Voice" in dock_text, dock_text
            assert "403" in dock_text, dock_text
            assert "Retry" in dock_text and "Test AI" in dock_text, dock_text
            page.evaluate("() => { stopNarration(false); state.envelope.preferences.layoutMode = 'Web Scroll'; render(); }")
            page.set_viewport_size({"width": 390, "height": 844})
            tts_mock["mode"] = "ok"
            print("   PASS iPad audioDock displays exact 403 error, Retry, and Test AI buttons")

            print("3f. Verifying empty-seed runMagicSync guard refuses to overwrite empty remote vault...")
            guard_res = page.evaluate("""async () => {
              let published = 0;
              const origPub = MagicVaultJS.publishToRelays;
              const origFetch = MagicVaultJS.fetchFromRelays;
              const origEnv = state.envelope;
              const origKey = state.aiConfig.apiKey;
              const origBusy = state.syncBusy;
              MagicVaultJS.fetchFromRelays = async () => [];
              MagicVaultJS.publishToRelays = async () => { published += 1; return 1; };
              state.syncBusy = false;
              state.envelope = { ...origEnv, updatedAtISO: SEED_BASELINE_ISO };
              state.aiConfig.apiKey = '';
              try {
                const ok = await runMagicSync(false);
                return { ok, published, status: state.magicStatusMsg, hasSecret: Boolean(state.magicVault.vaultSecret), origBusy };
              } finally {
                MagicVaultJS.publishToRelays = origPub;
                MagicVaultJS.fetchFromRelays = origFetch;
                state.envelope = origEnv;
                state.aiConfig.apiKey = origKey;
                state.syncBusy = origBusy;
              }
            }""")
            assert guard_res["ok"] is False and guard_res["published"] == 0, guard_res
            assert "Waiting for Mac" in guard_res["status"], guard_res
            print("   PASS empty-seed runMagicSync refused to overwrite Mac vault")

            print("4. Verifying Settings Sync/AI tabs + Live Diagnostic Card + #aiWizardModal...")
            page.click("#tab-settings")
            page.evaluate("() => setSettingsTab('sync')")
            assert page.locator("#enableMagicSyncBtn").count() == 0  # already paired from step 3
            assert "Instant Magic Sync" in page.inner_text("body")
            assert "v1.0.48" in page.inner_text("body")
            assert "SW v19" in page.inner_text("body")
            page.evaluate("() => setSettingsTab('ai')")
            diag_text = page.inner_text("#aiDiagnosticsBox")
            assert "v1.0.48" in diag_text and "SW v19" in diag_text, diag_text
            masked = page.inner_text("#maskedKeyPreview")
            assert masked == "AIza••••4321", f"Expected masked key AIza••••4321, got {masked!r}"
            assert "AIzaSySecretPersistenceTest987654321" not in diag_text, "Full plaintext API key leaked into diagnostics box!"
            captured_requests.clear()
            page.click("#testAllAIBtn")
            page.wait_for_function("() => !state.aiTestBusy && Boolean(document.getElementById('aiTestChatStatus')) && Boolean(document.getElementById('aiTestVoiceStatus'))", timeout=5000)
            chat_status = page.inner_text("#aiTestChatStatus")
            voice_status = page.inner_text("#aiTestVoiceStatus")
            assert "Connected" in chat_status, chat_status
            assert "Studio Voice OK" in voice_status, voice_status
            assert any("gemini-4-hydrogen:generateContent" in r["url"] and r["api_key"] == "AIzaSySecretPersistenceTest987654321" for r in captured_requests)
            assert any("gemini-3.8-flash-tts:generateContent" in r["url"] and r["api_key"] == "AIzaSySecretPersistenceTest987654321" for r in captured_requests)
            print("   PASS Settings AI live diagnostic card tested Chat + Studio Voice with masked key preview")

            page.click("#openAIWizardBtn")
            assert page.locator("#aiWizardModal:not(.hidden)").count() == 1
            page.click("#wizardNextBtn")
            assert "aistudio.google.com/apikey" in page.inner_text("#aiWizardModal")
            page.click("#wizardNextBtn")
            page.fill("#wizardManualKeyInput", "gsk_1234567890abcdefghijkl")
            assert "Groq Cloud" in page.inner_text("#wizardDetectHint")
            page.locator("#aiWizardModal").get_by_role("button", name="Connect", exact=True).click()
            assert "All Set" in page.inner_text("#aiWizardModal")
            page.click("#wizardDoneBtn")
            assert page.evaluate("() => state.aiConfig.modelName") == "openai/gpt-oss-120b"
            print("   PASS 3-step AI Setup Wizard & smart auto-detect work end-to-end")

            print("4b. Running Zero-Emoji DOM audit across all views, tabs, Focus Pill & Audio Dock...")
            emoji_re = __import__("re").compile(r"[\U0001F300-\U0001FAFF\u23E9-\u23FF\u25B6\u25C0\u2600-\u27BF\u2B00-\u2BFF]")
            views = [
                ("today", "() => { state.focusMode = false; switchTab('today'); }"),
                ("reader-passage", "() => { state.focusMode = false; state.envelope.preferences.layoutMode = 'Web Scroll'; openDay(3); }"),
                ("reader-context", "() => { openDay(3); setReaderSubTab('context'); }"),
                ("reader-quiz", "() => { openDay(3); setReaderSubTab('quiz'); }"),
                ("reader-words", "() => { openDay(3); setReaderSubTab('words'); }"),
                ("reader-ai", "() => { openDay(3); setReaderSubTab('ai'); }"),
                ("vocab", "() => { state.focusMode = false; switchTab('vocab'); }"),
                ("progress", "() => { state.focusMode = false; switchTab('progress'); }"),
                ("settings-reading", "() => { switchTab('settings'); setSettingsTab('reading'); }"),
                ("settings-ai", "() => { switchTab('settings'); setSettingsTab('ai'); }"),
                ("settings-sync", "() => { switchTab('settings'); setSettingsTab('sync'); }"),
                ("settings-cadence", "() => { switchTab('settings'); setSettingsTab('cadence'); }"),
                ("focus-dock", """() => {
                  state.envelope.preferences.layoutMode = 'Book Pages';
                  state.focusMode = true;
                  state.audioDay = 3;
                  state.audioDuration = 120;
                  state.audioCurrentTime = 20;
                  state.isSpeaking = true;
                  state.audioPaused = false;
                  state.audioUsingFallback = true;
                  state.audioError = 'HTTP 403 test';
                  state.audioDockCollapsed = false;
                  openDay(3);
                }"""),
            ]
            for label, js in views:
                page.evaluate(js)
                body_txt = page.inner_text("body")
                hits = emoji_re.findall(body_txt)
                assert not hits, f"Found emojis {hits} in view {label}"
            page.evaluate("() => { state.focusMode = false; state.audioDockCollapsed = false; stopNarration(true); render(); }")
            print("   PASS Zero emojis across all 13 rendered UI states")

            print("4c. Verifying restored Context tab for Day 3 & Day 7...")
            page.evaluate("() => { state.envelope.preferences.layoutMode = 'Web Scroll'; openDay(3); setReaderSubTab('context'); }")
            ctx3 = page.inner_text("#contextCard")
            ctx3_low = ctx3.lower()
            for needle in ["Author & Seminar Context", "Jacobean Crisis of Legitimacy", "Thinking Live in Blank Verse", "Dialogue with Day 2", "King Duncan"]:
                assert needle.lower() in ctx3_low, f"Missing {needle!r} in Day 3 context: {ctx3[:240]}"
            assert page.locator("details.disclosure-card summary", has_text="Edition & Source").count() == 1
            page.evaluate("() => { openDay(7); setReaderSubTab('context'); }")
            synth7 = page.inner_text("#unitSynthesisCard")
            assert "seven voices across twenty-seven centuries" in synth7.lower(), synth7[:200]
            assert "cross-era connections" in synth7.lower(), synth7[:200]
            print("   PASS Context tab displays Day 3 background/excerpt/edition and Day 7 unitSynthesis")

            print("4d. Verifying Zero-Overlap Focus Mode + Audio Dock geometry across iPhone & iPad viewports...")
            for vp_name, w, h in [("iPhone 390x844", 390, 844), ("iPad Portrait 820x1180", 820, 1180), ("iPad Landscape 1180x820", 1180, 820)]:
                page.set_viewport_size({"width": w, "height": h})
                for dock_mode, is_fallback in [("studio", False), ("fallback", True)]:
                    res = page.evaluate("""(isFallback) => {
                      state.envelope.preferences.layoutMode = 'Book Pages';
                      state.envelope.preferences.minimalistMode = false;
                      state.tab = 'reader';
                      state.selectedDay = 3;
                      state.readerSubTab = 'passage';
                      state.focusMode = true;
                      state.audioDay = 3;
                      state.audioDuration = 120;
                      state.audioCurrentTime = 24;
                      state.isSpeaking = true;
                      state.audioPaused = false;
                      state.audioEngine = isFallback ? 'Device Voice' : 'Studio Voice';
                      state.audioUsingFallback = isFallback;
                      state.audioError = isFallback ? 'HTTP 403 Forbidden: quota exceeded for project key' : '';
                      state.audioDockCollapsed = false;
                      render();
                      const rect = (id) => {
                        const el = document.getElementById(id);
                        return el ? el.getBoundingClientRect().toJSON() : null;
                      };
                      const pill = rect('focusPill');
                      const stage = rect('bookStage');
                      const footer = document.querySelector('.book-footer')?.getBoundingClientRect().toJSON();
                      const dock = rect('audioDock');
                      return { pill, stage, footer, dock };
                    }""", is_fallback)
                    assert res["pill"] and res["stage"] and res["footer"] and res["dock"], (vp_name, dock_mode, res)
                    assert res["pill"]["bottom"] <= res["stage"]["top"] + 2, (vp_name, dock_mode, "pill vs stage", res)
                    assert res["stage"]["bottom"] <= res["footer"]["top"] + 2, (vp_name, dock_mode, "stage vs footer", res)
                    assert res["footer"]["bottom"] <= res["dock"]["top"] + 2, (vp_name, dock_mode, "footer vs dock", res)
                page.click("#dockCollapseBtn")
                col_res = page.evaluate("""() => {
                  const dock = document.getElementById('audioDock');
                  const footer = document.querySelector('.book-footer')?.getBoundingClientRect().toJSON();
                  return {
                    collapsed: dock.classList.contains('collapsed'),
                    dock: dock.getBoundingClientRect().toJSON(),
                    footer
                  };
                }""")
                assert col_res["collapsed"], (vp_name, col_res)
                assert col_res["footer"]["bottom"] <= col_res["dock"]["top"] + 2, (vp_name, "collapsed overlap", col_res)
                assert col_res["dock"]["width"] < 260, (vp_name, "collapsed dock too wide", col_res)
            page.evaluate("() => { state.focusMode = false; state.audioDockCollapsed = false; stopNarration(true); render(); }")
            print("   PASS Zero-overlap Focus + Audio Dock + Collapse Pill across iPhone, iPad Portrait & iPad Landscape")

            print("4e. Verifying no horizontal overflow on iPhone/iPad & 2-col .ipad-grid on iPad...")
            for vp_name, w, h, expect_2col in [("iPhone 390x844", 390, 844, False), ("iPad Portrait 820x1180", 820, 1180, True), ("iPad Landscape 1180x820", 1180, 820, True)]:
                page.set_viewport_size({"width": w, "height": h})
                for tab in ["today", "reader", "vocab", "progress", "settings"]:
                    ov = page.evaluate("""(t) => {
                      state.envelope.preferences.layoutMode = 'Web Scroll';
                      state.envelope.preferences.minimalistMode = false;
                      state.focusMode = false;
                      if (t === 'reader') { openDay(3); setReaderSubTab('passage'); }
                      else { switchTab(t); }
                      const grid = document.querySelector('.ipad-grid, .ipad-grid-even');
                      const cols = grid ? getComputedStyle(grid).gridTemplateColumns.split(' ').filter(Boolean).length : 0;
                      return {
                        scrollW: document.documentElement.scrollWidth,
                        innerW: window.innerWidth,
                        cols
                      };
                    }""", tab)
                    assert ov["scrollW"] <= ov["innerW"] + 1, (vp_name, tab, ov)
                    if expect_2col and tab in ("today", "vocab", "progress"):
                        assert ov["cols"] == 2, (vp_name, tab, f"Expected 2-col grid, got {ov}")
            print("   PASS Zero horizontal overflow on iPhone/iPad & 2-column .ipad-grid active on iPad")

            print("4f. Verifying Day 1001 Extra Reading (The Experience Machine) on Today, Passage, Context & hidden after Done...")
            page.evaluate("() => { state.focusMode = false; switchTab('today'); }")
            extra_txt = page.inner_text("#extraReadingCard")
            assert "The Experience Machine" in extra_txt and "Robert Nozick" in extra_txt, extra_txt
            page.evaluate("() => openDay(1001)")
            passage_txt = page.inner_text(".passage-body")
            assert "indeterminate blob" in passage_txt and "an active verb" in passage_txt, passage_txt[:200]
            page.evaluate("() => setReaderSubTab('context')")
            ctx_txt = page.inner_text("#contextCard").lower()
            assert "three objections to simulated bliss" in ctx_txt, ctx_txt[:200]
            extra_after_done = page.evaluate("""() => {
              const ex = state.envelope.readings.find(r => r.dayNumber === 1001);
              ex.completed = true;
              switchTab('today');
              const countWhenDone = document.querySelectorAll('#extraReadingCard').length;
              ex.completed = false;
              return countWhenDone;
            }""")
            assert extra_after_done == 0, f"Expected #extraReadingCard hidden when done, got {extra_after_done}"
            print("   PASS Day 1001 Extra Reading live when unread & hidden from Today once completed")

            print("4g. Verifying Live Search in passage mode, clean reply UI, re-anchor catch-up & 224/672 horizon card...")
            search_res = page.evaluate("""async () => {
              state.aiConfig.provider = 'googleGemini';
              state.aiConfig.endpointURL = 'https://generativelanguage.googleapis.com';
              state.aiConfig.modelName = 'gemini-4-hydrogen';
              state.aiConfig.context = 'passage';
              state.aiConfig.enableGoogleSearch = true;
              state.aiConfig.apiKey = 'AIzaSySecretPersistenceTest987654321';
              saveAIConfig(true);
              openDay(5);
              setReaderSubTab('ai');
              let capturedBody = '';
              window.fetch = async (u, o) => {
                capturedBody = String(o?.body || '');
                return new Response(JSON.stringify({
                  candidates: [{
                    content: { parts: [{ text: 'Euripides sharpens Medea\\'s *"silence"* and *"deadlier thoughts"*.' }] },
                    groundingMetadata: {
                      webSearchQueries: ['Euripides Medea 431 BCE'],
                      groundingChunks: [{ web: { uri: 'https://example.org/medea', title: 'Perseus Medea' } }]
                    }
                  }]
                }), { headers: { 'Content-Type': 'application/json' } });
              };
              await sendSeminarMessage(5, 'Verify when Medea was first performed.');
              const bodyTxt = document.body.innerText;
              const hasSearchTool = capturedBody.includes('google_search');
              const hasToggleBtn = Boolean(document.getElementById('seminarSearchToggleBtn'));
              const sel = document.getElementById('seminarModelSelect');
              const modelOpts = sel ? Array.from(sel.options).map(o => o.value) : [];
              if (sel) {
                sel.value = 'gemini-helium';
                sel.dispatchEvent(new Event('change'));
              }
              const switchedToHelium = state.aiConfig.modelName === 'gemini-helium';
              const sel2 = document.getElementById('seminarModelSelect');
              if (sel2) {
                sel2.value = 'gemini-4-neon';
                sel2.dispatchEvent(new Event('change'));
              }
              const switchedToNeon = state.aiConfig.modelName === 'gemini-4-neon';
              document.getElementById('seminarSearchToggleBtn')?.click();
              const toggledOff = state.aiConfig.enableGoogleSearch === false;
              document.getElementById('seminarSearchToggleBtn')?.click();
              const toggledOn = state.aiConfig.enableGoogleSearch === true;
              return {
                hasSearchTool,
                hasToggleBtn,
                modelOpts,
                switchedToHelium,
                switchedToNeon,
                toggledOff,
                toggledOn,
                hasCitation: Boolean(document.querySelector('a[href="https://example.org/medea"]')),
                hasNoExactMatch: bodyTxt.includes('No exact match'),
                hasBlockClutter: /Block \\d+\\s*·/.test(bodyTxt)
              };
            }""")
            assert search_res["hasSearchTool"] and search_res["hasToggleBtn"], search_res
            assert "gemini-helium" in search_res["modelOpts"] and "gemini-4-neon" in search_res["modelOpts"] and "gemini-4-carbon" in search_res["modelOpts"], search_res
            assert search_res["switchedToHelium"] and search_res["switchedToNeon"], search_res
            assert search_res["toggledOff"] and search_res["toggledOn"], search_res
            assert search_res["hasCitation"], search_res
            assert not search_res["hasNoExactMatch"] and not search_res["hasBlockClutter"], search_res

            anchor_res = page.evaluate("""() => {
              state.envelope.preferences.hideFutureSpoilers = true;
              state.envelope.preferences.requireCompletionBeforeAdvancing = true;
              state.envelope.preferences.catchUpHistory = [];
              const streakBefore = computeStats().streak;
              reanchorScheduleToDay(7);
              const visibleDays = getVisibleReadings().filter(r => !(r.unitTheme || '').startsWith('Special Edition')).map(r => r.dayNumber);
              const offset = state.envelope.preferences.scheduleOffsetDays;
              const statsAfter = computeStats();
              const historyLen = (state.envelope.preferences.catchUpHistory || []).length;
              const day7 = state.envelope.readings.find(r => r.dayNumber === 7);
              const shiftedMatches = scheduleTodayBJTString() === day7.dateBJT;
              const staleRemote = JSON.parse(JSON.stringify(state.envelope));
              staleRemote.updatedAtISO = new Date(Date.now() + 60000).toISOString();
              staleRemote.preferences.scheduleOffsetDays = 0;
              staleRemote.preferences.manuallyUnlockedDays = [3, 4, 5, 6, 7, 8];
              staleRemote.edits = { ...staleRemote.edits, anchor: 1 };
              const merged = mergeEnvelopes(state.envelope, staleRemote);
              switchTab('today');
              const todayTxt = document.body.innerText;
              return {
                visibleDays,
                offset,
                streakBefore,
                streakAfter: statsAfter.streak,
                debtAfter: statsAfter.debtDays,
                historyLen,
                shiftedMatches,
                mergedOffset: merged.preferences.scheduleOffsetDays,
                mergedHas8: merged.preferences.manuallyUnlockedDays.includes(8),
                mergedHistoryLen: (merged.preferences.catchUpHistory || []).length,
                todayMentionsDay7: todayTxt.includes('Day 7')
              };
            }""")
            assert anchor_res["shiftedMatches"], anchor_res
            assert anchor_res["visibleDays"] == [1, 2, 3, 4, 5, 6, 7], anchor_res
            assert anchor_res["streakBefore"] == anchor_res["streakAfter"], anchor_res
            assert anchor_res["debtAfter"] == 0, anchor_res
            assert anchor_res["historyLen"] == 1 and anchor_res["mergedHistoryLen"] == 1, anchor_res
            assert anchor_res["mergedOffset"] == anchor_res["offset"], anchor_res
            assert not anchor_res["mergedHas8"], anchor_res
            assert anchor_res["todayMentionsDay7"], anchor_res

            page.evaluate("() => { switchTab('progress'); }")
            horizon_txt = page.inner_text("#horizonProgressCard")
            assert "224" in horizon_txt and "672" in horizon_txt, horizon_txt
            assert not emoji_re.findall(horizon_txt), horizon_txt
            catchup_txt = page.inner_text("#catchUpLogCard")
            assert "Catch-Up Anchor used: 1 time" in catchup_txt and "On Track · 0d Debt" in catchup_txt, catchup_txt
            assert not emoji_re.findall(catchup_txt), catchup_txt
            page.evaluate("() => { resetScheduleOffset(); switchTab('settings'); setSettingsTab('cadence'); }")
            cadence_txt = page.inner_text("#catchUpAnchorCard")
            assert "Catch-Up Schedule Anchor" in cadence_txt and not emoji_re.findall(cadence_txt), cadence_txt
            print("   PASS Inline Helium/Neon/Carbon switcher, Live Search, Catch-Up log + real streak preservation & 224/672 horizon verified")

            print("4h. Verifying v1.0.48 regressions: Day 8/9/10 jump, post-Day-7 anchor & legacy-Mac sync guard...")
            reg_res = page.evaluate("""() => {
              const savedEnv = JSON.parse(JSON.stringify(state.envelope));
              // Regression A: Days 1-7 done + manual [8] + offset 0 MUST keep Day 9 locked and next locked == 9 (NOT 10)
              for (let d = 1; d <= 7; d++) {
                const r = state.envelope.readings.find(x => x.dayNumber === d);
                if (r) { r.completed = true; r.completedAtISO = new Date().toISOString(); }
              }
              state.envelope.preferences.hideFutureSpoilers = true;
              state.envelope.preferences.requireCompletionBeforeAdvancing = true;
              state.envelope.preferences.scheduleOffsetDays = 0;
              state.envelope.preferences.anchoredDayNumber = null;
              state.envelope.preferences.manuallyUnlockedDays = [8];
              const visWithManual8 = getVisibleReadings().filter(r => !(r.unitTheme || '').startsWith('Special Edition')).map(r => r.dayNumber);
              const nextAfterManual8 = getNextLockedDay();

              // Regression B: Finishing Day 7 today -> getRecommendedAnchorDay() === 7; re-anchor locks Day 8 & 9 and hides Craft Note #7
              const recDay = getRecommendedAnchorDay();
              reanchorScheduleToDay(recDay);
              const visAfter7Anchor = getVisibleReadings().filter(r => !(r.unitTheme || '').startsWith('Special Edition')).map(r => r.dayNumber);
              const nextAfter7Anchor = getNextLockedDay();
              const unlockedSet = new Set(visAfter7Anchor);
              const note7 = (state.envelope.craftNotes || []).find(n => n.noteNumber === 7);
              const note7Visible = note7 ? visibleNote(note7, unlockedSet) : false;
              switchTab('today');
              const heroBtnText = document.querySelector('.folio .btn')?.textContent?.trim() || '';

              // Regression C: Legacy Mac (no scheduleOffsetDays field) echoing edits.anchor must NOT clobber offset/anchor/manual list
              const localAnchored = JSON.parse(JSON.stringify(state.envelope));
              localAnchored.preferences.scheduleOffsetDays = 23;
              localAnchored.preferences.anchoredDayNumber = 7;
              localAnchored.preferences.manuallyUnlockedDays = [];
              localAnchored.edits = { ...(localAnchored.edits || {}), anchor: 9999 };
              const legacyMac = JSON.parse(JSON.stringify(localAnchored));
              legacyMac.updatedAtISO = new Date(Date.now() + 120000).toISOString();
              delete legacyMac.preferences.scheduleOffsetDays;
              delete legacyMac.preferences.anchoredDayNumber;
              delete legacyMac.preferences.catchUpHistory;
              legacyMac.preferences.manuallyUnlockedDays = [8, 9];
              legacyMac.edits = { ...(legacyMac.edits || {}), anchor: 9999 };
              const mergedLegacy = mergeEnvelopes(localAnchored, legacyMac);

              state.envelope = savedEnv;
              return {
                visWithManual8,
                nextAfterManual8,
                recDay,
                visAfter7Anchor,
                nextAfter7Anchor,
                note7Visible,
                heroBtnText,
                mergedOffset: mergedLegacy.preferences.scheduleOffsetDays,
                mergedAnchor: mergedLegacy.preferences.anchoredDayNumber,
                mergedManual: mergedLegacy.preferences.manuallyUnlockedDays
              };
            }""")
            assert reg_res["visWithManual8"] == [1, 2, 3, 4, 5, 6, 7, 8], reg_res
            assert reg_res["nextAfterManual8"] == 9, reg_res
            assert reg_res["recDay"] == 7, reg_res
            assert reg_res["visAfter7Anchor"] == [1, 2, 3, 4, 5, 6, 7], reg_res
            assert reg_res["nextAfter7Anchor"] == 8, reg_res
            assert not reg_res["note7Visible"], reg_res
            assert "Review reading" in reg_res["heroBtnText"], reg_res
            assert reg_res["mergedOffset"] == 23 and reg_res["mergedAnchor"] == 7 and reg_res["mergedManual"] == [], reg_res
            print("   PASS All v1.0.48 regressions verified (no Day 9/10 jump, smart Day 7 anchor, Note #7 hidden, legacy-Mac guard)")

            assert not errors, errors
            browser.close()

        print("5. Verifying JS -> Swift BIP-340 event verify & AES-256-GCM delta decrypt...")
        run_swift_fixture({"MAGIC_INTEROP_IN": js_in_container})
        print("ALL MAGIC SYNC SWIFT <-> JS INTEROP & UI CHECKS PASSED!")

if __name__ == "__main__":
    main()
