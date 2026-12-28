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
            page.route(
                "**/*",
                lambda r: r.fulfill(path=DOCS / r.request.url.split("/")[-1])
                if r.request.url.startswith("https://fixture.invalid/")
                else r.abort(),
            )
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

            print("3. Verifying IndexedDB encrypted AI key persistence across reload + no plaintext in localStorage...")
            page.evaluate("""async (secret) => {
              state.magicVault.vaultSecret = secret;
              state.magicVault.syncAIConfig = true;
              state.aiConfig.provider = 'googleGemini';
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
            restored_key = page.evaluate("() => state.aiConfig.apiKey")
            assert restored_key == "AIzaSySecretPersistenceTest987654321", f"Expected restored key, got {restored_key!r}"
            print("   PASS encrypted IndexedDB AI key restored after reload (with sessionStorage cleared) and zero localStorage leak")

            print("4. Verifying Settings Sync/AI tabs + #openAIWizardBtn + 3-step #aiWizardModal...")
            page.click("#tab-settings")
            page.evaluate("() => setSettingsTab('sync')")
            assert page.locator("#enableMagicSyncBtn").count() == 0  # already paired from step 3
            assert "Instant Magic Sync" in page.inner_text("body")
            page.evaluate("() => setSettingsTab('ai')")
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

            assert not errors, errors
            browser.close()

        print("5. Verifying JS -> Swift BIP-340 event verify & AES-256-GCM delta decrypt...")
        run_swift_fixture({"MAGIC_INTEROP_IN": js_in_container})
        print("ALL MAGIC SYNC SWIFT <-> JS INTEROP & UI CHECKS PASSED!")

if __name__ == "__main__":
    main()
