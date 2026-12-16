"""Run with Playwright and Chromium. All requests stay inside the fixture."""
import json
import shutil
from pathlib import Path
from playwright.sync_api import sync_playwright

root = Path(__file__).resolve().parents[1] / 'docs'
with sync_playwright() as pw:
    browser = pw.chromium.launch(executable_path=shutil.which('chromium'))
    page = browser.new_page(service_workers='block', viewport={'width':390,'height':844})
    page.set_default_timeout(3200)
    errors = []
    page.on('pageerror', lambda e: errors.append(str(e)))
    page.route('**/*', lambda r: r.fulfill(path=root/r.request.url.split('/')[-1])
               if r.request.url.startswith('https://fixture.invalid/') else r.abort())
    page.goto('https://fixture.invalid/index.html')
    page.click('.folio button')
    run = page.evaluate
    page.fill('#reflectionInput','My unfinished "draft"')
    page.click('#tab-progress')
    page.click('#tab-reader')
    assert page.input_value('#reflectionInput')=='My unfinished "draft"'
    page.reload()
    page.click('.folio button')
    assert page.input_value('#reflectionInput')=='My unfinished "draft"'
    assert run("""async()=>{
      state.syncConfig={gistId:'fixture',githubToken:'mock'};
      const calls=[];
      window.fetch=async(u,o)=>{calls.push(o.method||'GET');return new Response(JSON.stringify({files:{'daily-reading-sync.json':{content:'invalid'}}}))};
      await runAutoSync();
      state.syncConfig={};
      return calls;
    }""")==['GET']
    run("setReaderSubTab('quiz')")
    page.click('button:has-text("Submit & Complete")')
    assert not run("state.envelope.readings[2].completed")
    page.locator('.quiz-option').first.click()
    page.get_by_text('Skip',exact=True).nth(1).click()
    page.get_by_text('Skip',exact=True).nth(2).click()
    page.click('button:has-text("Submit & Complete")')
    assert run("state.envelope.readings[2].completed")
    assert run("""()=>{
      const old=makeDefaultEnvelope(),fresh=makeDefaultEnvelope();
      const word=old.readings[2].vocabulary[0];
      word.mastered=true;old.readings[2].personalReflection='old';
      fresh.edits={'reflection:3':1,['word:3:'+word.word.toLowerCase()]:1};
      return [[old,fresh],[fresh,old]].every(([x,y])=>{
        const m=mergeEnvelopes(x,y);
        return !m.lastResetAtISO&&!m.readings[2].personalReflection&&!m.readings[2].vocabulary[0].mastered;
      });
    }""")
    run("""()=>{openDay(3);const range=document.createRange();range.selectNodeContents(document.querySelector('.passage-block'));getSelection().removeAllRanges();getSelection().addRange(range);askSelection(3)}""")
    assert 'language' in page.input_value('#aiDraftInput')
    page.fill('#aiDraftInput','Why?')
    assert run("""async()=>{
      state.envelope.scholarMemory.readerBioAndGoals='PRIVATE_SENTINEL';
      state.aiConfig.apiKey='fixture-only';saveAIConfig();
      let request;
      window.fetch=async(u,o)=>{request=o.body;return new Response(JSON.stringify({candidates:[{content:{parts:[{text:'“A fabricated quotation here”'}]},groundingMetadata:{webSearchQueries:['play'],groundingChunks:[{web:{uri:'https://example.org',title:'Source'}}]}}]}))};
      await sendSeminarMessage(3);
      return !request.includes('PRIVATE_SENTINEL') && !localStorage.getItem(AI_CFG_KEY).includes('fixture-only') && state.envelope.seminarHistoryByDay[3].at(-1).citations.length===1;
    }""")
    assert 'No exact match' in page.inner_text('body')
    assert page.locator('a[href="https://example.org"]').count()==1
    page.fill('#aiDraftInput','A second question')
    run("""async()=>{window.fetch=async()=>new Response('{}');await sendSeminarMessage(3)}""")
    assert page.input_value('#aiDraftInput')=='A second question'
    assert run('state.envelope.seminarHistoryByDay[3].length')==2
    assert not errors,errors
    browser.close()
    print('Passed browser checks for drafts, sync, quiz, selected text, privacy, sources and failure recovery.')
