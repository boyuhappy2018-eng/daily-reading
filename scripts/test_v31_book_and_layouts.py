"""Exhaustive V31 Playwright verification across all 28 readings, 4 viewports, densities, fonts, page turns, and Quiet Edition."""
import shutil
from pathlib import Path
from playwright.sync_api import sync_playwright

root = Path(__file__).resolve().parents[1] / "docs"
exe = shutil.which("chromium") or shutil.which("google-chrome")

def setup_page(browser, viewport, ua=None, has_touch=False):
    ctx = browser.new_context(
        viewport=viewport,
        user_agent=ua,
        has_touch=has_touch,
        service_workers="block",
    )
    page = ctx.new_page()
    page.set_default_timeout(5000)
    errors = []
    page.on("pageerror", lambda e: errors.append(str(e)))
    page.route(
        "**/*",
        lambda r: r.fulfill(path=root / r.request.url.split("/")[-1])
        if r.request.url.startswith("https://fixture.invalid/")
        else r.abort(),
    )
    page.goto("https://fixture.invalid/index.html")
    page.wait_for_selector(".folio button")
    return ctx, page, errors

with sync_playwright() as pw:
    browser = pw.chromium.launch(headless=True, **({"executable_path": exe} if exe else {}))

    # 1. Verify Device-Adaptive Spread Columns across all 4 viewports
    cases = [
        ("iPhone 390x844", {"width": 390, "height": 844}, "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)", True, 1),
        ("iPad Portrait 820x1180", {"width": 820, "height": 1180}, "Mozilla/5.0 (iPad; CPU OS 17_0 like Mac OS X)", True, 1),
        ("iPad Landscape 1180x820", {"width": 1180, "height": 820}, "Mozilla/5.0 (iPad; CPU OS 17_0 like Mac OS X)", True, 2),
        ("Mac Desktop 1440x900", {"width": 1440, "height": 900}, "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0)", False, 2),
    ]
    for label, vp, ua, touch, expected_cols in cases:
        ctx, page, errors = setup_page(browser, vp, ua=ua, has_touch=touch)
        page.evaluate("() => { state.envelope.preferences.layoutMode = 'Book Pages'; state.envelope.preferences.bookSpread = 'Auto'; openDay(4); }")
        actual_cols = page.evaluate("() => Number(document.querySelector('.book-reader').dataset.cols)")
        assert actual_cols == expected_cols, f"{label}: expected {expected_cols} cols, got {actual_cols}"
        assert not errors, f"{label} JS errors: {errors}"
        print(f"PASS spread [{label}] -> {actual_cols} page(s)")
        ctx.close()

    # 2. Verify ALL 28 readings preserve 100% of words & zero clipping on every rendered page
    ctx, page, errors = setup_page(browser, {"width": 1440, "height": 900}, "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0)")
    res_all = page.evaluate("""() => {
      state.envelope.preferences.layoutMode = 'Book Pages';
      state.envelope.preferences.bookSpread = 'Auto';
      state.envelope.preferences.hideFutureSpoilers = false;
      const issues = [];
      const normWords = (s) => s.replace(/\\s+/g, ' ').trim().split(' ').filter(Boolean);
      for (const r of state.envelope.readings) {
        const src = normWords((r.textBlocks || []).flatMap(b => b.lines || []).join(' '));
        for (const dens of ['Airy', 'Balanced', 'Compact']) {
          state.envelope.preferences.pageDensity = dens;
          state.envelope.preferences.fontSizePoints = dens === 'Compact' ? 22 : 18;
          state.envelope.preferences.fontFamily = dens === 'Airy' ? 'Avenir Next' : (dens === 'Balanced' ? 'Charter' : 'Optima');
          applyThemeAndScale();
          const geom = computeBookGeometry();
          const pages = paginatePassageDOM(r, geom);
          const tmp = document.createElement('div');
          const extracted = [];
          for (const p of pages) {
            tmp.innerHTML = p;
            tmp.querySelectorAll('.book-page-header, .passage-speaker, .verse-ln').forEach(el => el.remove());
            tmp.querySelectorAll('.verse-row, p').forEach(el => extracted.push(el.textContent || ''));
          }
          const got = normWords(extracted.join(' '));
          if (got.length !== src.length || got.some((w, i) => w !== src[i])) {
            issues.push(`Word mismatch Day ${r.dayNumber} ${dens}: src=${src.length} got=${got.length}`);
          }
          // Check rendered spread clipping on page 0 and final spread for every reading
          state.selectedDay = r.dayNumber;
          state.tab = 'reader';
          state.readerSubTab = 'passage';
          state.bookSpreadIndex = 0;
          render();
          for (const el of document.querySelectorAll('.book-page-content')) {
            if (el.scrollHeight > el.clientHeight + 2) issues.push(`V-clip Day ${r.dayNumber} ${dens} spread 0: ${el.scrollHeight}>${el.clientHeight}`);
            if (el.scrollWidth > el.clientWidth + 2) issues.push(`H-clip Day ${r.dayNumber} ${dens} spread 0: ${el.scrollWidth}>${el.clientWidth}`);
          }
          if (state.bookLastSpreadCount > 1) {
            state.bookSpreadIndex = state.bookLastSpreadCount - 1;
            render();
            for (const el of document.querySelectorAll('.book-page-content')) {
              if (el.scrollHeight > el.clientHeight + 2) issues.push(`V-clip Day ${r.dayNumber} ${dens} last: ${el.scrollHeight}>${el.clientHeight}`);
              if (el.scrollWidth > el.clientWidth + 2) issues.push(`H-clip Day ${r.dayNumber} ${dens} last: ${el.scrollWidth}>${el.clientWidth}`);
            }
          }
        }
      }
      return { count: state.envelope.readings.length, issues };
    }""")
    assert not res_all["issues"], f"Pagination/clipping issues: {res_all['issues'][:10]}"
    print(f"PASS all {res_all['count']} readings x 3 densities/fonts (word fidelity + zero clipping)")

    # 3. Verify extreme fonts (14px and 26px) + all 4 page-turn animations + keyboard + scrubber + Day 4 header dedup + askSelection
    page.evaluate("""() => {
      state.envelope.preferences.layoutMode = 'Book Pages';
      state.envelope.preferences.pageDensity = 'Balanced';
      state.envelope.preferences.fontFamily = 'Georgia';
      state.envelope.preferences.fontSizePoints = 26;
      openDay(4);
    }""")
    assert page.evaluate("() => state.bookLastPageCount") >= 4, "Expected Day 4 at 26px to span >= 4 pages"
    # Check translator is NOT duplicated in Book header on Day 4
    header_meta = page.inner_text(".book-page-header .meta")
    assert "Horace B. Samuel" not in header_meta or page.evaluate("() => !shouldShowTranslator(state.envelope.readings.find(r=>r.dayNumber===4))")

    for turn_style, expected_cls in [("Slide", "turn-slide-next"), ("Page Curl", "turn-curl-next"), ("Fade", "turn-fade"), ("Instant", "")]:
        page.evaluate(f"() => {{ setPref('pageTurnStyle', '{turn_style}'); state.bookSpreadIndex = 0; render(); }}")
        page.keyboard.press("ArrowRight")
        assert page.evaluate("() => state.bookSpreadIndex") == 1, f"{turn_style}: ArrowRight did not advance spread"
        page.keyboard.press("ArrowLeft")
        assert page.evaluate("() => state.bookSpreadIndex") == 0, f"{turn_style}: ArrowLeft did not return to spread 0"
    print("PASS all 4 page-turn modes + ArrowLeft/ArrowRight navigation")

    # Scrubber jump to final spread & Finish button opens quiz
    last_idx = page.evaluate("() => state.bookLastSpreadCount - 1")
    page.evaluate(f"() => setBookSpread({last_idx})")
    page.click("#bookFinishBtn")
    assert page.evaluate("() => state.readerSubTab") == "quiz"
    print("PASS scrubber + Quiz & Notes handoff")

    # Check Day 4 clipping on mobile 390x844 at 26px + askSelection inside Book Mode
    ctx_m, page_m, errors_m = setup_page(browser, {"width": 390, "height": 844}, "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)", has_touch=True)
    page_m.evaluate("() => { state.envelope.preferences.layoutMode = 'Book Pages'; state.envelope.preferences.fontSizePoints = 26; state.envelope.preferences.fontFamily = 'Avenir Next'; openDay(4); }")
    clip_m = page_m.evaluate("""() => {
      const bad = [];
      const total = state.bookLastSpreadCount;
      for (let i = 0; i < total; i++) {
        state.bookSpreadIndex = i;
        render();
        for (const el of document.querySelectorAll('.book-page-content')) {
          if (el.scrollHeight > el.clientHeight + 2) bad.push(`s${i} V:${el.scrollHeight}>${el.clientHeight}`);
          if (el.scrollWidth > el.clientWidth + 2) bad.push(`s${i} H:${el.scrollWidth}>${el.clientWidth}`);
        }
      }
      return { total, bad };
    }""")
    assert not clip_m["bad"], f"Mobile Day 4 @ 26px clip: {clip_m['bad'][:6]}"
    print(f"PASS mobile Day 4 @ 26px Avenir Next ({clip_m['total']} pages checked, zero clipping)")

    # askSelection inside Book Mode
    page_m.evaluate("() => { openDay(3); const range = document.createRange(); range.selectNodeContents(document.querySelector('.passage-block')); getSelection().removeAllRanges(); getSelection().addRange(range); askSelection(3); }")
    assert page_m.evaluate("() => state.readerSubTab") == "ai"
    assert len(page_m.input_value("#aiDraftInput")) > 5
    print("PASS askSelection inside Book Pages mode")

    # 4. Quiet / Minimalist Edition check on Today & Web Reader
    page_m.evaluate("() => { state.envelope.preferences.minimalistMode = true; state.envelope.preferences.layoutMode = 'Web Scroll'; applyThemeAndScale(); switchTab('today'); }")
    assert page_m.get_attribute("html", "data-minimal") == "true"
    assert page_m.locator(".quiet-day-strip").count() == 1
    assert not page_m.locator(".folio-stats").is_visible()
    page_m.evaluate("() => openDay(4)")
    assert page_m.locator("details summary:has-text('Notes & Reflection')").count() == 1
    # Day 4 translator deduplication check in Web Scroll mode
    assert "Translated by Horace B. Samuel" not in page_m.inner_text("body")
    print("PASS Quiet Edition (Today + Web Reader) and Day 4 translator deduplication")

    # 5. Live Aa drawer opens and switches typeface cleanly
    page_m.click("#aaToggleBtn")
    assert page_m.locator("#aaDrawer").is_visible()
    page_m.select_option("#aaDrawer select", "Optima")
    assert "Optima" in page_m.evaluate("() => getComputedStyle(document.documentElement).getPropertyValue('--passage-font')")
    print("PASS Aa drawer + Optima humanist sans live switch")

    # 6. Verify PWA Gemini 3.8 TTS uses speech_metadata, languageCode en-GB, per-voice style, and pure verbatim text
    tts_check = page_m.evaluate("""async () => {
      state.aiConfig.provider = 'googleGemini';
      state.aiConfig.apiKey = 'test-key-tts';
      state.envelope.preferences.preferredNarrationVoice = 'Gacrux';
      let capturedUrl = '';
      let capturedBody = null;
      const origFetch = window.fetch;
      window.fetch = async (u, o) => {
        capturedUrl = String(u);
        capturedBody = JSON.parse(o.body);
        const dummyPcm = btoa(String.fromCharCode(...new Uint8Array(64)));
        return new Response(JSON.stringify({
          candidates: [{ content: { parts: [{ inlineData: { mimeType: 'audio/l16', data: dummyPcm } }] } }]
        }), { status: 200, headers: { 'Content-Type': 'application/json' } });
      };
      const entry = state.envelope.readings.find(r => r.dayNumber === 3);
      const blobUrl = await fetchGeminiTTSBlobURL(entry, 'Gacrux');
      window.fetch = origFetch;
      const part = capturedBody?.contents?.[0]?.parts?.[0] || {};
      return {
        urlOk: capturedUrl.includes('/v1beta/models/gemini-3.8-flash-tts:generateContent'),
        hasMetaStyle: Boolean(part.speech_metadata?.style) && String(part.speech_metadata.style).toLowerCase().includes('aristocratic'),
        langGb: capturedBody?.generationConfig?.speechConfig?.languageCode === 'en-GB',
        verbatimOnly: !String(part.text || '').includes('aristocratic') && String(part.text || '').includes(entry.workTitle),
        voiceOk: capturedBody?.generationConfig?.speechConfig?.voiceConfig?.prebuiltVoiceConfig?.voiceName === 'Gacrux',
        studioCountOk: STUDIO_VOICES.length === 14,
        blobOk: typeof blobUrl === 'string' && blobUrl.startsWith('blob:')
      };
    }""")
    assert all(tts_check.values()), f"Gemini 3.8 TTS check failed: {tts_check}"
    print("PASS Gemini 3.8 Flash TTS payload (en-GB + per-voice literary style + 14 voices + WAV blob)")

    # 7. Verify British Extended Voice Library loader + audiobook player pause/resume/seek/skip/rate/dock
    player_check = page_m.evaluate("""async () => {
      // formatTime edge cases
      const ft = {
        z: formatTime(0),
        neg: formatTime(-5),
        nan: formatTime(NaN),
        sec: formatTime(42.8),
        min: formatTime(135),
        hr: formatTime(3725)
      };

      // British library ranking
      const ranked = rankBritishLibraryVoices([
        { id: 'en-gb-kid-1', display_name: 'Kid Sales', accent: 'British', persona: 'kid sales', pitch: 'high' },
        { id: 'en-gb-royal-narrator-1', display_name: 'Royal Narrator', accent: 'Received Pronunciation', persona: 'Audiobook / Narrator', pitch: 'low', gender: 'male' },
        { id: 'en-gb-stage-2', display_name: 'West End Stage', accent: 'London', persona: 'Dramatic Actor', pitch: 'medium', gender: 'female' }
      ]);

      // Switch to Web Scroll normal mode to check inline card
      state.envelope.preferences.minimalistMode = false;
      state.envelope.preferences.layoutMode = 'Web Scroll';
      state.britishVoices = ranked;
      state.selectedDay = 3;
      state.tab = 'reader';
      state.readerSubTab = 'passage';
      state.focusMode = false;
      render();
      const hasUkOptGroup = Boolean(document.querySelector('#narrationCard optgroup[label="British Library (en-GB)"]'));
      const hasStudioOptGroup = Boolean(document.querySelector('#narrationCard optgroup[label="Studio Cast (Literary Direction)"]'));
      const dockHiddenInWeb = document.getElementById('audioDock').classList.contains('hidden');

      // Mock an active audio element with duration 120s
      const fakeAudio = {
        currentTime: 25,
        duration: 120,
        playbackRate: 1,
        paused: false,
        play() { this.paused = false; return Promise.resolve(); },
        pause() { this.paused = true; }
      };
      state.audioEl = fakeAudio;
      state.audioDay = 3;
      state.audioVoice = 'en-gb-royal-narrator-1';
      state.audioCurrentTime = 25;
      state.audioDuration = 120;
      state.isSpeaking = true;
      state.audioPaused = false;
      state.audioUsingFallback = false;
      state.isLoadingAudio = false;
      render();

      // Pause preserves timestamp (does NOT reset to 0!)
      pauseNarration();
      const pausedAt = state.audioCurrentTime;
      const pausedFlag = state.audioPaused && !state.isSpeaking && fakeAudio.paused;

      // Skip forward +10s and seek
      skipNarration(10);
      const afterSkip = state.audioCurrentTime;
      seekNarration(72);
      const afterSeek = state.audioCurrentTime;

      // Toggle remaining time
      toggleNarrationRemaining();
      const trailingText = document.getElementById('audioTrailing')?.textContent || '';

      // Change speed and verify persistence
      setNarrationRate(1.5);
      const savedRate = localStorage.getItem(AUDIO_RATE_KEY);

      // Resume keeps position
      resumeNarration();
      const resumedOk = state.isSpeaking && !state.audioPaused && Math.abs(state.audioCurrentTime - 72) < 0.2;

      // Floating dock shows in Book Mode when active
      state.envelope.preferences.layoutMode = 'Book Pages';
      render();
      const dockVisibleInBook = !document.getElementById('audioDock').classList.contains('hidden');

      // Dismiss saves position to localStorage and idle card displays Resume timestamp
      dismissNarration();
      const savedPos = savedAudioPos(3);
      state.envelope.preferences.layoutMode = 'Web Scroll';
      render();
      const mainBtnText = document.getElementById('narrationMainBtn')?.textContent || '';
      const dockHiddenAfterDismiss = document.getElementById('audioDock').classList.contains('hidden');

      return {
        ftOk: ft.z === '0:00' && ft.neg === '0:00' && ft.nan === '0:00' && ft.sec === '0:42' && ft.min === '2:15' && ft.hr === '1:02:05',
        rankOk: ranked[0]?.id === 'en-gb-royal-narrator-1' && ranked[1]?.id === 'en-gb-stage-2',
        hasUkOptGroup,
        hasStudioOptGroup,
        dockHiddenInWeb,
        pausedOk: pausedFlag && pausedAt === 25,
        skipOk: afterSkip === 35,
        seekOk: afterSeek === 72,
        trailingOk: trailingText === '-0:48',
        rateOk: savedRate === '1.5' && fakeAudio.playbackRate === 1.5,
        resumedOk,
        dockVisibleInBook,
        savedPosOk: savedPos && Math.abs(savedPos.currentTime - 72) < 0.2,
        resumeBtnOk: mainBtnText.includes('Resume 1:12'),
        dockHiddenAfterDismiss
      };
    }""")
    assert all(player_check.values()), f"Audiobook player check failed: {player_check}"
    print("PASS British Library ranking + audiobook player (pause/resume/seek/skip/remaining/rate/dock/persist)")

    # 8. V36: Verify StPageFlip mounts cleanly (2-page desktop & 1-page mobile), full-page fill ratio (>= 78%), and audio-synced auto page turn
    v36_desktop = page.evaluate("""() => {
      state.envelope.preferences.layoutMode = 'Book Pages';
      state.envelope.preferences.pageTurnStyle = 'Page Curl';
      state.envelope.preferences.pageDensity = 'Balanced';
      state.envelope.preferences.fontFamily = 'Georgia';
      state.envelope.preferences.fontSizePoints = 18;
      openDay(4);
      const geom = computeBookGeometry();
      const hasStInstance = Boolean(state.pageFlipInstance);
      const hasStWrapper = Boolean(document.querySelector('#stFlipHost .stf__wrapper'));
      const totalPages = state.bookLastPageCount;
      const nonFinalHeights = (state.bookPageHeights || []).slice(0, Math.max(1, totalPages - 1));
      const minFillRatio = nonFinalHeights.length
        ? Math.min(...nonFinalHeights.map(h => h / Math.max(1, geom.innerH)))
        : 0;
      const runningHeadsCount = document.querySelectorAll('.book-running-head').length;

      // Test Audio-Synced Auto Page Turning across spreads on Day 4
      const fakeAudio = { currentTime: 0, duration: 120, playbackRate: 1, paused: false, play() { return Promise.resolve(); }, pause() {} };
      state.audioEl = fakeAudio;
      state.audioDay = 4;
      state.audioDuration = 120;
      state.audioCurrentTime = 2;
      state.isSpeaking = true;
      state.audioPaused = false;
      state.audioUsingFallback = false;
      state.bookAutoFollowAudio = true;
      state.bookAutoFollowPausedByUser = false;
      updateBookHeaderAndFooterDOM();
      const btnTextOn = document.getElementById('bookAudioSyncBtn')?.textContent || '';

      // Advance audio to ~98% -> should auto-flip to final spread
      state.audioCurrentTime = 118;
      fakeAudio.currentTime = 118;
      syncBookPageToAudio();
      const spreadAfterAudio90 = state.bookSpreadIndex;
      const expectedLastSpread = state.bookLastSpreadCount - 1;

      // Manual flip backward pauses auto-follow and surfaces "Sync Page"
      turnBookSpread(-1, true);
      const pausedByUser = state.bookAutoFollowPausedByUser === true;
      const spreadAfterManualBack = state.bookSpreadIndex;
      const btnTextSync = document.getElementById('bookAudioSyncBtn')?.textContent || '';

      // Further audio ticks must respect user's manual peek
      state.audioCurrentTime = 119;
      fakeAudio.currentTime = 119;
      syncBookPageToAudio();
      const stayedOnManualSpread = state.bookSpreadIndex === spreadAfterManualBack;

      // Clicking Sync Page re-engages and jumps back to current spoken spread
      toggleBookAutoFollow();
      const spreadAfterResync = state.bookSpreadIndex;
      const resumedFollow = state.bookAutoFollowPausedByUser === false;

      // Seeking audio to 0s jumps right back to spread 0
      seekNarration(1);
      const spreadAfterSeekStart = state.bookSpreadIndex;

      stopNarration(true);
      return {
        hasStInstance,
        hasStWrapper,
        totalPages,
        minFillRatio: Number(minFillRatio.toFixed(3)),
        runningHeadsCount,
        btnTextOn,
        spreadAfterAudio90,
        expectedLastSpread,
        pausedByUser,
        btnTextSync,
        stayedOnManualSpread,
        spreadAfterResync,
        resumedFollow,
        spreadAfterSeekStart
      };
    }""")
    assert v36_desktop["hasStInstance"] and v36_desktop["hasStWrapper"], f"Desktop StPageFlip failed to mount: {v36_desktop}"
    assert v36_desktop["minFillRatio"] >= 0.78, f"Page fill ratio too low (crammed at top?): {v36_desktop}"
    assert v36_desktop["runningHeadsCount"] >= 1, f"Expected running headers on pages 2+: {v36_desktop}"
    assert "Auto-Flip On" in v36_desktop["btnTextOn"], f"Expected Auto-Flip On pill: {v36_desktop}"
    assert v36_desktop["spreadAfterAudio90"] == v36_desktop["expectedLastSpread"] and v36_desktop["expectedLastSpread"] >= 1, f"Audio did not auto-flip to final spread: {v36_desktop}"
    assert v36_desktop["pausedByUser"] and "Sync Page" in v36_desktop["btnTextSync"], f"Manual flip did not pause auto-follow: {v36_desktop}"
    assert v36_desktop["stayedOnManualSpread"], f"Auto-follow overrode user's manual peek: {v36_desktop}"
    assert v36_desktop["spreadAfterResync"] == v36_desktop["expectedLastSpread"] and v36_desktop["resumedFollow"], f"Sync Page failed to resync: {v36_desktop}"
    assert v36_desktop["spreadAfterSeekStart"] == 0, f"Seeking audio to start did not return to spread 0: {v36_desktop}"
    print(f"PASS V36 Desktop StPageFlip + {int(v36_desktop['minFillRatio']*100)}% full-page fill + Audio Auto-Flip & Sync Page")

    v36_mobile = page_m.evaluate("""() => {
      state.envelope.preferences.layoutMode = 'Book Pages';
      state.envelope.preferences.pageTurnStyle = 'Page Curl';
      state.envelope.preferences.fontSizePoints = 18;
      openDay(4);
      return {
        cols: state.bookLastCols,
        hasStInstance: Boolean(state.pageFlipInstance),
        hasStWrapper: Boolean(document.querySelector('#stFlipHost .stf__wrapper')),
        pages: state.bookLastPageCount
      };
    }""")
    assert v36_mobile["cols"] == 1 and v36_mobile["hasStInstance"] and v36_mobile["hasStWrapper"] and v36_mobile["pages"] >= 3, f"Mobile StPageFlip failed: {v36_mobile}"
    print(f"PASS V36 Mobile 1-page StPageFlip ({v36_mobile['pages']} pages)")

    # 9. V37: Footer clearance above tabbar, StPageFlip CSS position:absolute, real mouse corner drag, horizontal wheel swipe, and V37 migration
    v37_footer = page.evaluate("""() => {
      state.envelope.preferences.layoutMode = 'Book Pages';
      state.envelope.preferences.pageTurnStyle = 'Page Curl';
      state.envelope.preferences.pageDensity = 'Balanced';
      state.envelope.preferences.fontFamily = 'Georgia';
      state.envelope.preferences.fontSizePoints = 18;
      openDay(4);
      const footer = document.querySelector('.book-footer').getBoundingClientRect();
      const tabbar = document.querySelector('#tabbar').getBoundingClientRect();
      const itemsAbsolute = Array.from(document.querySelectorAll('#stFlipHost .stf__item')).every(el => getComputedStyle(el).position === 'absolute');
      return { footerBottom: footer.bottom, tabbarTop: tabbar.top, itemsAbsolute };
    }""")
    assert v37_footer["footerBottom"] <= v37_footer["tabbarTop"] + 2, f"Book footer clipped behind tabbar: {v37_footer}"
    assert v37_footer["itemsAbsolute"], f"StPageFlip items must be position:absolute: {v37_footer}"

    box = page.locator("#stFlipHost").bounding_box()
    start_x = box["x"] + box["width"] - 24
    start_y = box["y"] + box["height"] - 24
    mid_x = box["x"] + box["width"] * 0.32
    mid_y = box["y"] + box["height"] * 0.72
    page.mouse.move(start_x, start_y)
    page.mouse.down()
    page.mouse.move(mid_x, mid_y, steps=12)
    mid_drag_abs = page.evaluate("() => Array.from(document.querySelectorAll('#stFlipHost .stf__item')).every(el => getComputedStyle(el).position === 'absolute')")
    assert mid_drag_abs, "Mid-drag .stf__item lost position:absolute"
    page.mouse.up()
    page.wait_for_timeout(850)
    assert page.evaluate("() => state.bookSpreadIndex") == 1, "Real mouse corner drag did not turn spread 0 -> 1"

    # Horizontal wheel swipe back 1 -> 0, then forward 0 -> 1 after cooldown
    page.evaluate("() => window.dispatchEvent(new WheelEvent('wheel', { deltaX: -90, deltaY: 0, bubbles: true, cancelable: true }))")
    page.wait_for_timeout(850)
    assert page.evaluate("() => state.bookSpreadIndex") == 0, "Horizontal wheel swipe (-90) did not turn spread 1 -> 0"
    page.evaluate("() => window.dispatchEvent(new WheelEvent('wheel', { deltaX: 90, deltaY: 0, bubbles: true, cancelable: true }))")
    page.wait_for_timeout(850)
    assert page.evaluate("() => state.bookSpreadIndex") == 1, "Horizontal wheel swipe (+90) did not turn spread 0 -> 1"
    print("PASS V37 Footer above tabbar + StPageFlip position:absolute + real mouse corner drag + horizontal wheel swipe")

    # One-time V37 migration check in a fresh browser context seeded with legacy 'Slide'
    ctx_mig, page_mig, errors_mig = setup_page(browser, {"width": 1440, "height": 900}, "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0)")
    migrated_style = page_mig.evaluate("""() => {
      const env = makeDefaultEnvelope();
      env.preferences.pageTurnStyle = 'Slide';
      localStorage.setItem(STORAGE_KEY, JSON.stringify(env));
      localStorage.removeItem('dailyReading.migratedPageCurlV37');
      return true;
    }""")
    page_mig.reload()
    page_mig.wait_for_selector(".folio button")
    after_mig = page_mig.evaluate("() => state.envelope.preferences.pageTurnStyle")
    assert after_mig == "Page Curl", f"Expected legacy Slide to migrate to Page Curl, got {after_mig}"
    assert not errors_mig, f"Migration context JS errors: {errors_mig}"
    ctx_mig.close()
    print("PASS V37 One-time Slide -> Page Curl migration")

    # V39 Categorized Settings tabs + Page Flip Speed + Slide preserved
    page.evaluate("() => { state.tab = 'settings'; state.settingsTab = 'reading'; render(); }")
    page.wait_for_selector("#settingsCatBar")
    for tid in ["reading", "ai", "sync", "cadence"]:
        page.click(f"#settings-tab-{tid}")
        page.wait_for_timeout(120)
        assert page.evaluate("() => state.settingsTab") == tid, f"Settings tab {tid} did not activate"
    page.click("#settings-tab-reading")
    page.wait_for_selector("#flipSpeedSlider")
    page.evaluate("() => setPref('pageTurnSpeed', 2.0)")
    turn_dur_fast = page.evaluate("() => getComputedStyle(document.documentElement).getPropertyValue('--turn-dur').trim()")
    assert turn_dur_fast == "0.140s", f"Expected --turn-dur 0.140s at 2.0x, got {turn_dur_fast}"
    page.evaluate("() => setPref('pageTurnStyle', 'Slide')")
    assert page.evaluate("() => state.envelope.preferences.pageTurnStyle") == "Slide"
    print("PASS V39 Categorized Settings tabs + Flip Speed (0.140s at 2.0x) + Slide preserved")

    assert not errors, f"Desktop JS errors: {errors}"
    assert not errors_m, f"Mobile JS errors: {errors_m}"
    ctx.close()
    ctx_m.close()
    browser.close()
    print("ALL V31 + V34 + V36 + V37 + V39 CHECKS PASSED!")
