#!/usr/bin/env python3
"""
Builds and verifies `Curriculum_Unit1_Full.json` by extracting verbatim public-domain
passages from MIT Shakespeare, Wikisource, and MIT Internet Classics Archive, then
pairing them with original seminar study apparatus, Craft Notes #3-6, Week 1 Craft Quiz,
and Monthly Milestone Exam #1.
"""

import html
import json
import pathlib
import re
import urllib.parse
import urllib.request
from html.parser import HTMLParser


import time

def fetch_text(url: str) -> str:
    time.sleep(1.2)
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": "DailyReadingCurriculumVerifier/1.0 (https://github.com/daily-reading; educational-canon@example.org)"
        },
    )
    with urllib.request.urlopen(req, timeout=20) as resp:
        return resp.read().decode("utf-8", errors="ignore")


def fetch_wikisource_html(page: str) -> str:
    url = (
        f"https://en.wikisource.org/w/api.php?action=parse"
        f"&page={urllib.parse.quote(page)}&redirects=1&prop=text&format=json"
    )
    data = json.loads(fetch_text(url))
    return data["parse"]["text"]["*"]


def strip_tags(raw_html: str) -> str:
    # Remove footnote sups and page numbers in Wikisource
    cleaned = re.sub(r"<sup[^>]*>.*?</sup>", "", raw_html, flags=re.DOTALL)
    cleaned = re.sub(r"<span class=\"pagenum\"[^>]*>.*?</span>", "", cleaned, flags=re.DOTALL)
    cleaned = re.sub(r"<span class=\"ws-pagenum\"[^>]*>.*?</span>", "", cleaned, flags=re.DOTALL)
    cleaned = re.sub(r"<style[^>]*>.*?</style>", "", cleaned, flags=re.DOTALL)
    cleaned = re.sub(r"<br\s*/?>", "\n", cleaned, flags=re.IGNORECASE)
    cleaned = re.sub(r"<[^>]+>", "", cleaned)
    cleaned = html.unescape(cleaned)
    cleaned = cleaned.replace("\u200b", "")
    return cleaned


def extract_macbeth_blocks() -> list[dict]:
    raw = fetch_text("https://shakespeare.mit.edu/macbeth/macbeth.1.7.html")
    # Extract first soliloquy lines inside <BLOCKQUOTE> following <A NAME=speech1>
    m1 = re.search(
        r"<A NAME=speech1><b>MACBETH</b></a>\s*<blockquote>(.*?)</blockquote>",
        raw,
        flags=re.DOTALL | re.IGNORECASE,
    )
    assert m1, "Could not locate Macbeth Act 1 Scene 7 speech 1"
    lines_raw = re.findall(r"<A NAME=\d+>(.*?)</A>", m1.group(1), flags=re.DOTALL | re.IGNORECASE)
    soliloquy_lines = [html.unescape(re.sub(r"<[^>]+>", "", ln)).strip() for ln in lines_raw]
    # First 28 lines stop right before "Enter LADY MACBETH" ("And falls on the other.")
    soliloquy_28 = [ln for ln in soliloquy_lines if ln and not ln.startswith("How now")][:28]

    # Also grab Lady Macbeth's famous challenge (speech 6: "Was the hope drunk...") and Macbeth's reply (speech 7)
    m6 = re.search(
        r"<A NAME=speech6><b>LADY MACBETH</b></a>\s*<blockquote>(.*?)</blockquote>",
        raw,
        flags=re.DOTALL | re.IGNORECASE,
    )
    m7 = re.search(
        r"<A NAME=speech7><b>MACBETH</b></a>\s*<blockquote>(.*?)</blockquote>",
        raw,
        flags=re.DOTALL | re.IGNORECASE,
    )
    lady_lines = [
        html.unescape(re.sub(r"<[^>]+>", "", ln)).strip()
        for ln in re.findall(r"<A NAME=\d+>(.*?)</A>", m6.group(1), flags=re.DOTALL | re.IGNORECASE)
    ]
    macbeth_reply = [
        html.unescape(re.sub(r"<[^>]+>", "", ln)).strip()
        for ln in re.findall(r"<A NAME=\d+>(.*?)</A>", m7.group(1), flags=re.DOTALL | re.IGNORECASE)
    ]

    return [
        {"type": "verse_quote", "speaker": "Macbeth", "lines": soliloquy_28},
        {"type": "dialogue", "speaker": "Lady Macbeth", "lines": [ln for ln in lady_lines if ln]},
        {"type": "dialogue", "speaker": "Macbeth", "lines": [ln for ln in macbeth_reply if ln]},
    ]


def extract_nietzsche_blocks() -> list[dict]:
    ws_html = fetch_wikisource_html("The_Genealogy_of_Morals/First_Essay")
    paragraphs = [
        re.sub(r"\s+", " ", strip_tags(p)).strip()
        for p in re.findall(r"<p>(.*?)</p>", ws_html, flags=re.DOTALL)
    ]
    sec10_idx = next(
        i for i, p in enumerate(paragraphs) if "The revolt of the slaves in morals begins" in p
    )
    p1 = paragraphs[sec10_idx]
    p2 = paragraphs[sec10_idx + 1]
    return [
        {"type": "prose_paragraph", "lines": [p1]},
        {"type": "prose_paragraph", "lines": [p2]},
    ]


def extract_medea_blocks() -> list[dict]:
    raw = fetch_text("https://classics.mit.edu/Euripides/medea.html")
    # Locate Medea's entrance speech ("From the house I have come forth, Corinthian ladies")
    m = re.search(
        r"<BLOCKQUOTE>(From the house I have come forth.*?)</BLOCKQUOTE>",
        raw,
        flags=re.DOTALL | re.IGNORECASE,
    )
    assert m, "Could not locate Medea speech to Corinthian women"
    speech_html = m.group(1)
    # Split on <P> or double <BR>
    raw_chunks = re.split(r"(?:<P>|<br\s*/?>\s*<br\s*/?>)", speech_html, flags=re.IGNORECASE)
    blocks = []
    for ch in raw_chunks:
        txt = re.sub(r"\s+", " ", strip_tags(ch)).strip()
        if txt:
            blocks.append({"type": "prose_paragraph", "lines": [txt]})
    return blocks


def extract_blake_poison_tree_blocks() -> list[dict]:
    ws_html = fetch_wikisource_html("Songs of Innocence and of Experience (1826)/Songs of Experience/A Poison Tree")
    block_match = re.search(r"<div class=\"wst-block-center\"[^>]*>(.*?)</div>", ws_html, flags=re.DOTALL)
    assert block_match, "Could not locate wst-block-center in 1826 A Poison Tree"
    stanza_ps = re.findall(r"<p>(.*?)</p>", block_match.group(1), flags=re.DOTALL)
    stanza_blocks = []
    for st_html in stanza_ps:
        lines = [ln.strip() for ln in strip_tags(st_html).splitlines() if ln.strip()]
        if lines:
            stanza_blocks.append({"type": "stanza", "lines": lines})
    assert len(stanza_blocks) == 4, f"Expected 4 stanzas in A Poison Tree, got {len(stanza_blocks)}"
    return stanza_blocks


def extract_shelley_ozymandias_blocks() -> list[dict]:
    ws_html = fetch_wikisource_html("Rosalind_and_Helen,_A_Modern_Eclogue_(1819)/Sonnet")
    poem_match = re.search(r"<div class=\"[^\"]*poem[^\"]*\">(.*?)</div>", ws_html, flags=re.DOTALL)
    assert poem_match, "Could not locate poem div in 1819 Sonnet (Ozymandias)"
    poem_txt = strip_tags(poem_match.group(1)).strip()
    lines = [
        ln.strip()
        for ln in poem_txt.splitlines()
        if ln.strip()
        and not ln.strip().upper().startswith("SONNET")
        and not ln.strip().upper().startswith("OZYMANDI")
    ]
    assert len(lines) == 14, f"Expected 14 sonnet lines in Ozymandias, got {len(lines)}: {lines}"
    return [{"type": "stanza", "lines": lines}]


def build_payload() -> dict:
    macbeth_blocks = extract_macbeth_blocks()
    nietzsche_blocks = extract_nietzsche_blocks()
    medea_blocks = extract_medea_blocks()
    blake_blocks = extract_blake_poison_tree_blocks()
    shelley_blocks = extract_shelley_ozymandias_blocks()

    readings = [
        {
            "dayNumber": 3,
            "dateBJT": "2026-12-03",
            "unitNumber": 1,
            "unitTheme": "Unit 1: Wrath, Pride & Power",
            "eraLabel": "Renaissance & Early Modern",
            "genreLabel": "Tragic Drama",
            "author": "William Shakespeare",
            "workTitle": "Macbeth",
            "excerptLabel": "Act I, Scene vii (Soliloquy & Dialogue with Lady Macbeth)",
            "year": "c. 1606 (First Folio 1623)",
            "sourceLabel": "MIT Complete Works of Shakespeare",
            "sourceURL": "https://shakespeare.mit.edu/macbeth/macbeth.1.7.html",
            "estimatedMinutes": "7-9 min",
            "isExcerpt": True,
            "excerptContext": "Hosting King Duncan under his own roof at Inverness, Macbeth steps away from the royal banquet to weigh the moral horror and political blowback of regicide before Lady Macbeth confronts his hesitation.",
            "textBlocks": macbeth_blocks,
            "authorBackground": [
                {
                    "heading": "Jacobean Crisis of Legitimacy",
                    "body": "Performed around 1606 before King James I in the wake of the Gunpowder Plot, Macbeth dramatizes regicide not merely as a political coup, but as a rupture in hospitality, kinship, and psychological sanity."
                },
                {
                    "heading": "Thinking Live in Blank Verse",
                    "body": "Unlike Homer's public epic narrator or Machiavelli's coolly analytical adviser, Shakespeare puts us inside a mind catching itself in the act of self-destruction—naming every moral reason to stop right before yielding to pride."
                },
                {
                    "heading": "Dialogue with Day 2",
                    "body": "Machiavelli warned that power seized without manifest justification breeds ruin; Macbeth foresees that exact 'even-handed justice' returning the poisoned chalice to his own lips."
                }
            ],
            "vocabulary": [
                {"word": "trammel", "partOfSpeech": "v.", "definition": "to catch, bind, or entangle as in a net; to contain consequences."},
                {"word": "surcease", "partOfSpeech": "n.", "definition": "cessation or final end; here, King Duncan's death."},
                {"word": "chalice", "partOfSpeech": "n.", "definition": "a ceremonial goblet or cup."},
                {"word": "cherubim", "partOfSpeech": "n.", "definition": "angelic beings attending heaven; here, heralds of moral outrage."},
                {"word": "afeard", "partOfSpeech": "adj.", "definition": "frightened or deterred by fear (early modern English)."}
            ],
            "openQuestion": "Why does seeing the moral cost of an ambition with crystal clarity so rarely stop someone from pursuing it?",
            "quiz": [
                {
                    "id": "Q1",
                    "prompt": "What two obligations beyond ordinary subjecthood make murdering Duncan a 'double trust' violation for Macbeth?",
                    "options": [
                        {"key": "A", "text": "He is both Duncan's kinsman and his host, who ought to bar the door against a murderer."},
                        {"key": "B", "text": "He owes Duncan gold from war spoils and a royal marriage treaty."},
                        {"key": "C", "text": "He swore an oath to Banquo and to the English ambassadors."},
                        {"key": "D", "text": "He serves as both High Priest and Lord Chancellor of Scotland."}
                    ],
                    "correctKey": "A",
                    "explanation": "Macbeth notes he is Duncan's kinsman and subject, and also his host who should shut the door against his murderer rather than bear the knife himself."
                },
                {
                    "id": "Q2",
                    "prompt": "At the close of his soliloquy, what single motive does Macbeth admit is driving his intent?",
                    "options": [
                        {"key": "A", "text": "Righteous anger at Duncan's tyrannical taxation."},
                        {"key": "B", "text": "Vaulting ambition, which overleaps itself and falls on the other side."},
                        {"key": "C", "text": "Fear that Malcolm will banish him from Inverness."},
                        {"key": "D", "text": "Loyalty to ancient Scottish clan law."}
                    ],
                    "correctKey": "B",
                    "explanation": "Having praised Duncan's gentle virtues, Macbeth confesses he has 'no spur / To prick the sides of my intent, but only / Vaulting ambition.'"
                },
                {
                    "id": "Q3",
                    "prompt": "How does Macbeth initially counter Lady Macbeth when she attacks his manhood?",
                    "options": [
                        {"key": "A", "text": "He claims the witches' prophecy was merely a drunken dream."},
                        {"key": "B", "text": "He declares, 'I dare do all that may become a man; / Who dares do more is none.'"},
                        {"key": "C", "text": "He threatens to report her conspiracy to Duncan's guards."},
                        {"key": "D", "text": "He agrees immediately without offering any moral objection."}
                    ],
                    "correctKey": "B",
                    "explanation": "Macbeth briefly defends a moral boundary to courage—that overstepping humanity makes one less than a man, not more."
                }
            ],
            "completed": False
        },
        {
            "dayNumber": 4,
            "dateBJT": "2026-12-04",
            "unitNumber": 1,
            "unitTheme": "Unit 1: Wrath, Pride & Power",
            "eraLabel": "19th-Century Philosophy",
            "genreLabel": "Moral Philosophy",
            "author": "Friedrich Nietzsche",
            "workTitle": "On the Genealogy of Morals",
            "excerptLabel": "First Essay: 'Good and Evil,' 'Good and Bad,' Section 10 (tr. Horace B. Samuel)",
            "year": "1887 (tr. 1913)",
            "translator": "Horace B. Samuel (1913)",
            "sourceLabel": "Wikisource / T. N. Foulis 1913 Edition",
            "sourceURL": "https://en.wikisource.org/wiki/The_Genealogy_of_Morals/First_Essay",
            "estimatedMinutes": "8-10 min",
            "isExcerpt": True,
            "excerptContext": "Investigating the historical psychology behind moral language, Nietzsche contrasts the spontaneous self-affirmation of ancient aristocratic values with a reactive morality born out of powerlessness and wounded pride.",
            "textBlocks": nietzsche_blocks,
            "authorBackground": [
                {
                    "heading": "From Philology to Moral Genealogy",
                    "body": "Trained as a classical philologist—appointed professor at Basel at just twenty-four—Nietzsche (1844-1900) used Greek and Latin word histories to argue that moral values are not eternal truths, but historical inventions shaped by power."
                },
                {
                    "heading": "The Psychology of Ressentiment",
                    "body": "In Section 10, Samuel translates Nietzsche's French term ressentiment as 'resentment': when blocked from direct action (unlike Achilles' immediate wrath), wounded pride turns inward and takes 'imaginary revenge' by rebranding strength itself as 'evil.'"
                },
                {
                    "heading": "Reading Critically in Seminar",
                    "body": "University seminars read Nietzsche neither to endorse aristocratic elitism uncritically nor to dismiss him, but to test his unsettling diagnostic question: when can moral condemnation secretly disguise envy or revenge?"
                }
            ],
            "vocabulary": [
                {"word": "resentment", "partOfSpeech": "n.", "definition": "festering, powerless hostility (ressentiment) seeking compensation through imaginary moral revenge."},
                {"word": "volte-face", "partOfSpeech": "n.", "definition": "an abrupt reversal of direction or evaluative standpoint."},
                {"word": "antithesis", "partOfSpeech": "n.", "definition": "a direct contrast or opposite used here as a foil for self-affirmation."},
                {"word": "superciliousness", "partOfSpeech": "n.", "definition": "aloof, haughty disdain arising from an assumed superiority."},
                {"word": "nonchalance", "partOfSpeech": "n.", "definition": "casual composure and unbothered indifference."}
            ],
            "openQuestion": "How can we tell whether our moral outrage springs from genuine love of justice or from disguised resentment?",
            "quiz": [
                {
                    "id": "Q1",
                    "prompt": "According to Nietzsche in Section 10, how does 'slave morality' differ at its starting point from 'aristocratic morality'?",
                    "options": [
                        {"key": "A", "text": "Aristocratic morality begins by saying an exultant 'yes' to itself, whereas slave morality begins reactively by saying 'no' to what is outside itself."},
                        {"key": "B", "text": "Aristocratic morality relies on written legal codes, whereas slave morality relies solely on epic poetry."},
                        {"key": "C", "text": "Slave morality ignores external stimuli completely, whereas aristocratic morality is purely passive."},
                        {"key": "D", "text": "Both moralities originate from identical utilitarian calculations of economic profit."}
                    ],
                    "correctKey": "A",
                    "explanation": "Nietzsche argues that noble valuation grows spontaneously from self-affirmation ('yes'), while resentment-driven valuation requires an external enemy to say 'no' to first."
                },
                {
                    "id": "Q2",
                    "prompt": "Why does Nietzsche claim that creatures of resentment resort to 'an imaginary revenge'?",
                    "options": [
                        {"key": "A", "text": "Because they prefer artistic daydreaming to political life."},
                        {"key": "B", "text": "Because they are deprived of the direct outlet of action and compensate by creating new moral values."},
                        {"key": "C", "text": "Because Greek tragedy forbade physical conflict on stage."},
                        {"key": "D", "text": "Because they have forgotten the names of their adversaries."}
                    ],
                    "correctKey": "B",
                    "explanation": "Deprived of direct outward action, resentment becomes 'creative' and compensates through symbolic or moral revaluation."
                },
                {
                    "id": "Q3",
                    "prompt": "Why does Nietzsche argue that aristocratic contempt distorts its target less severely than vindictive hatred does?",
                    "options": [
                        {"key": "A", "text": "Because aristocrats study empirical sociology before judging others."},
                        {"key": "B", "text": "Because contempt contains too much casual nonchalance and impatience to turn its object into a monstrous caricature."},
                        {"key": "C", "text": "Because aristocrats never use negative adjectives in their language."},
                        {"key": "D", "text": "Because contempt is always expressed in private letters rather than public speech."}
                    ],
                    "correctKey": "B",
                    "explanation": "Contempt mixes casualness and personal exultation, whereas powerless hatred obsessively caricatures its enemy into a monster."
                }
            ],
            "completed": False
        },
        {
            "dayNumber": 5,
            "dateBJT": "2026-12-05",
            "unitNumber": 1,
            "unitTheme": "Unit 1: Wrath, Pride & Power",
            "eraLabel": "Antiquity",
            "genreLabel": "Greek Tragedy",
            "author": "Euripides",
            "workTitle": "Medea",
            "excerptLabel": "Medea's Speech to the Women of Corinth (tr. E. P. Coleridge)",
            "year": "431 BCE (tr. 1891)",
            "translator": "E. P. Coleridge (1891)",
            "sourceLabel": "MIT Internet Classics Archive",
            "sourceURL": "https://classics.mit.edu/Euripides/medea.html",
            "estimatedMinutes": "7-9 min",
            "isExcerpt": True,
            "excerptContext": "Abandoned in Corinth after Jason forsakes her to marry King Creon's daughter, the exiled Colchian princess Medea steps calmly out of her house to win the Corinthian women's solidarity and silence.",
            "textBlocks": medea_blocks,
            "authorBackground": [
                {
                    "heading": "Euripides the Subversive",
                    "body": "First staged at Athens's City Dionysia in 431 BCE—the very year the Peloponnesian War erupted—Medea shocked its Athenian male audience (placing third) by handing the sharpest rhetorical indictment of Greek patriarchy to a foreign sorceress."
                },
                {
                    "heading": "Rhetorical Calculation Behind Grief",
                    "body": "Inside the house, Medea howled in raw torment; the instant she crosses the threshold into public view, she masters her voice, builds shared sisterhood with the Chorus, and extracts a fatal vow of silence."
                },
                {
                    "heading": "Heroic Pride Transposed",
                    "body": "Scholars note that Euripides gives Medea the exact code of Homeric warrior honor (like Achilles in Day 1): an unbearable refusal to be mocked by enemies, turned lethal by statelessness."
                }
            ],
            "vocabulary": [
                {"word": "discernment", "partOfSpeech": "n.", "definition": "acute, fair-minded judgment able to perceive inner character beyond appearances."},
                {"word": "churlishness", "partOfSpeech": "n.", "definition": "stubborn, surly, or ungracious disregard for fellow citizens."},
                {"word": "hapless", "partOfSpeech": "adj.", "definition": "unfortunate or exposed to unmerited hardship."},
                {"word": "destitute", "partOfSpeech": "adj.", "definition": "utterly deprived of shelter, homeland, or support."},
                {"word": "timorous", "partOfSpeech": "adj.", "definition": "fearful, hesitant, or easily intimidated."}
            ],
            "openQuestion": "Where does righteous lucidity about an injustice end and destructive obsession begin?",
            "quiz": [
                {
                    "id": "Q1",
                    "prompt": "How does Medea compare the danger of childbirth to men's service in battle?",
                    "options": [
                        {"key": "A", "text": "She agrees that soldiers face far greater peril than wives indoors."},
                        {"key": "B", "text": "She declares she would rather stand three times in battle array than give birth once."},
                        {"key": "C", "text": "She argues that both tasks carry identical honor in Corinthian law."},
                        {"key": "D", "text": "She says only Spartan women understand the hardships of war."}
                    ],
                    "correctKey": "B",
                    "explanation": "Rebuking men's claim that women live safely at home, Medea says she would gladly stand in battle array three times rather than give birth once."
                },
                {
                    "id": "Q2",
                    "prompt": "How does Medea distinguish her desperate situation from that of the Corinthian women?",
                    "options": [
                        {"key": "A", "text": "They possess a city, a father's house, and friends, whereas she is stateless and without kinsmen for refuge."},
                        {"key": "B", "text": "They are wealthy priestesses, whereas she has never known royal rank."},
                        {"key": "C", "text": "They are permitted to vote in the assembly, whereas she cannot speak Greek."},
                        {"key": "D", "text": "They have no children, whereas she has grown sons in Athens."}
                    ],
                    "correctKey": "A",
                    "explanation": "Medea points out that the Corinthian women have a homeland, family home, and friends, while she is a citiless exile from a foreign shore."
                },
                {
                    "id": "Q3",
                    "prompt": "What single favor ('boon') does Medea ask of the Chorus at the end of her speech?",
                    "options": [
                        {"key": "A", "text": "Weapons to arm her servants against King Creon."},
                        {"key": "B", "text": "Gold to bribe the harbor guards for passage back to Colchis."},
                        {"key": "C", "text": "Their silence if she devises a way to avenge herself on Jason."},
                        {"key": "D", "text": "That they plead with Jason's new bride to call off the wedding."}
                    ],
                    "correctKey": "C",
                    "explanation": "Medea asks for one boon alone—their silence should she find a way or means to avenge her husband's betrayal."
                }
            ],
            "completed": False
        },
        {
            "dayNumber": 6,
            "dateBJT": "2026-12-06",
            "unitNumber": 1,
            "unitTheme": "Unit 1: Wrath, Pride & Power",
            "eraLabel": "Romanticism",
            "genreLabel": "Lyric Poetry",
            "author": "William Blake",
            "workTitle": "A Poison Tree",
            "excerptLabel": "Complete Poem (Songs of Experience)",
            "year": "1794",
            "sourceLabel": "Wikisource / Songs of Innocence and of Experience (1794)",
            "sourceURL": "https://en.wikisource.org/wiki/A_Poison_Tree",
            "estimatedMinutes": "5-6 min",
            "isExcerpt": False,
            "textBlocks": blake_blocks,
            "authorBackground": [
                {
                    "heading": "Engraver, Visionary & Moral Psychologist",
                    "body": "William Blake (1757-1827) etched his Songs of Innocence and of Experience on illuminated copper plates, pairing nursery-rhyme simplicity of meter with unsettling psychological depth."
                },
                {
                    "heading": "Spoken Wrath vs. Cultivated Wrath",
                    "body": "Notice the chilling structural pivot between Lines 1-2 and Lines 3-4: anger spoken aloud dissolves, whereas anger politely concealed behind 'smiles' and 'soft deceitful wiles' ferments into something lethal."
                },
                {
                    "heading": "Echoes Across Unit 1",
                    "body": "Blake compresses Nietzsche's hidden ressentiment and Medea's smiling strategic secrecy into sixteen devastating lines—Originally drafted in Blake's notebook under the title 'Christian Forbearance.'"
                }
            ],
            "vocabulary": [
                {"word": "wrath", "partOfSpeech": "n.", "definition": "fierce, vengeful anger or indignation."},
                {"word": "foe", "partOfSpeech": "n.", "definition": "an enemy or adversary."},
                {"word": "deceitful", "partOfSpeech": "adj.", "definition": "deliberately misleading; concealing true intent behind false warmth."},
                {"word": "wiles", "partOfSpeech": "n. pl.", "definition": "artful stratagems or subtle tricks used to manipulate another."},
                {"word": "beheld", "partOfSpeech": "v.", "definition": "saw or gazed upon (past tense of behold)."}
            ],
            "openQuestion": "Does unspoken anger vanish when we hide it behind politeness, or does silence merely help it grow?",
            "quiz": [
                {
                    "id": "Q1",
                    "prompt": "In the opening quatrain, what causes the speaker's anger toward his friend to end while his anger toward his foe grows?",
                    "options": [
                        {"key": "A", "text": "His friend apologizes with gifts, whereas his foe flees the city."},
                        {"key": "B", "text": "He told his wrath to his friend, whereas he told it not to his foe."},
                        {"key": "C", "text": "His friend is weaker than he is, whereas his foe commands an army."},
                        {"key": "D", "text": "Time heals the first quarrel over ten years, whereas the second occurred yesterday."}
                    ],
                    "correctKey": "B",
                    "explanation": "Honest expression ('I told my wrath, my wrath did end') resolves the first anger; suppression ('I told it not, my wrath did grow') feeds the second."
                },
                {
                    "id": "Q2",
                    "prompt": "With what metaphors does the speaker nurture the hidden anger in Stanza 2?",
                    "options": [
                        {"key": "A", "text": "Watering it with fears and tears, and sunning it with smiles and soft deceitful wiles."},
                        {"key": "B", "text": "Forging it with iron and quenching it in winter snow."},
                        {"key": "C", "text": "Locking it inside a stone tower guarded by hounds."},
                        {"key": "D", "text": "Writing it down in a secret ledger every midnight."}
                    ],
                    "correctKey": "A",
                    "explanation": "Blake turns repressed hostility into horticulture: watered in fears and tears, sunned with smiles and deceitful wiles."
                },
                {
                    "id": "Q3",
                    "prompt": "How does the poem conclude on the morning after the foe steals into the speaker's garden?",
                    "options": [
                        {"key": "A", "text": "The speaker forgives his foe beneath the tree at dawn."},
                        {"key": "B", "text": "The tree withers away once its fruit is shared."},
                        {"key": "C", "text": "In the morning the speaker is glad as he sees his foe outstretched beneath the tree."},
                        {"key": "D", "text": "The speaker himself eats the apple by mistake."}
                    ],
                    "correctKey": "C",
                    "explanation": "The chilling final lines reveal the speaker 'glad' at dawn upon seeing his foe outstretched beneath the tree."
                }
            ],
            "completed": False
        },
        {
            "dayNumber": 7,
            "dateBJT": "2026-12-07",
            "unitNumber": 1,
            "unitTheme": "Unit 1: Wrath, Pride & Power",
            "eraLabel": "Romanticism",
            "genreLabel": "Sonnet",
            "author": "Percy Bysshe Shelley",
            "workTitle": "Ozymandias",
            "excerptLabel": "Complete Sonnet (The Examiner, 1818)",
            "year": "1818",
            "sourceLabel": "Wikisource / The Examiner (11 January 1818)",
            "sourceURL": "https://en.wikisource.org/wiki/Ozymandias_(Shelley)",
            "estimatedMinutes": "5-7 min",
            "isExcerpt": False,
            "textBlocks": shelley_blocks,
            "authorBackground": [
                {
                    "heading": "Ramesses II & the British Museum",
                    "body": "Prompted by news that a colossal granite fragment of Pharaoh Ramesses II ('Ozymandias' in Greek) was arriving in London, Percy Bysshe Shelley (1792-1822) composed this sonnet in a friendly Christmas 1817 writing competition with Horace Smith."
                },
                {
                    "heading": "Nested Framing & Irony",
                    "body": "Notice how Shelley distances the tyrant through three nested voices: the speaker quotes a 'traveller,' who describes a 'sculptor,' who carved Ozymandias's boast. Power cannot even speak for itself directly—only art and ruin survive."
                },
                {
                    "heading": "Capstone of Unit 1",
                    "body": "After six days of warring kings, calculating princes, ambitious regicides, and vengeful exiles, Shelley answers all grandiosity with three quiet words: 'Nothing beside remains.'"
                }
            ],
            "vocabulary": [
                {"word": "antique", "partOfSpeech": "adj.", "definition": "belonging to ancient history; of deep antiquity."},
                {"word": "trunkless", "partOfSpeech": "adj.", "definition": "lacking a torso or central body."},
                {"word": "visage", "partOfSpeech": "n.", "definition": "a face or sculpted facial countenance."},
                {"word": "pedestal", "partOfSpeech": "n.", "definition": "the stone base supporting a statue or monument."},
                {"word": "colossal", "partOfSpeech": "adj.", "definition": "immense in scale, monumentality, or ambition."}
            ],
            "openQuestion": "If time levels every empire to sand, why does art outlast the rulers it depicts?",
            "quiz": [
                {
                    "id": "Q1",
                    "prompt": "Whose skill preserves Ozymandias's 'sneer of cold command' even after the statue has shattered?",
                    "options": [
                        {"key": "A", "text": "The pharaoh's royal generals who guarded the tomb."},
                        {"key": "B", "text": "The sculptor, who read those passions well and stamped them on lifeless stone."},
                        {"key": "C", "text": "A Roman emperor who restored the monument."},
                        {"key": "D", "text": "Desert priests who repainted the inscription each spring."}
                    ],
                    "correctKey": "B",
                    "explanation": "The shattered visage tells 'that its sculptor well those passions read / Which yet survive, stamped on these lifeless things.'"
                },
                {
                    "id": "Q2",
                    "prompt": "What creates the central situational irony of the pedestal's inscription ('Look on my Works, ye Mighty, and despair!')?",
                    "options": [
                        {"key": "A", "text": "The inscription is written in a language nobody can translate."},
                        {"key": "B", "text": "Ozymandias meant the mighty to despair at his rivalless grandeur, yet nothing beside remains except bare desert Wreck."},
                        {"key": "C", "text": "The traveller refuses to read the pedestal aloud."},
                        {"key": "D", "text": "A thriving metropolis now surrounds the statue."}
                    ],
                    "correctKey": "B",
                    "explanation": "Intended as a boast of invincible empire, the command now points only to colossal decay and endless empty sand."
                },
                {
                    "id": "Q3",
                    "prompt": "How many narrative layers separate the reader from Ozymandias's own voice?",
                    "options": [
                        {"key": "A", "text": "None—Ozymandias narrates the sonnet directly in the first person."},
                        {"key": "B", "text": "Multiple nested frames: the poem's 'I' quotes a traveller describing the sculptor's ruin and pedestal inscription."},
                        {"key": "C", "text": "A Chorus of Theban elders interrupts the pharaoh mid-speech."},
                        {"key": "D", "text": "Two competing historians debate the statue in footnotes."}
                    ],
                    "correctKey": "B",
                    "explanation": "Shelley filters Ozymandias's boast through the speaker, the traveller, and the sculptor's stone, stripping the king of direct authority."
                }
            ],
            "unitSynthesis": {
                "unitNumber": 1,
                "unitTheme": "Unit 1: Wrath, Pride & Power",
                "synthesisHeadline": "Seven Voices Across Twenty-Seven Centuries: Anatomy of Unchecked Will",
                "intellectualSynthesis": [
                    "Across Unit 1, you traced power from outward explosion to inward corrosion and finally to historical erasure. In Homer's Iliad (Day 1), Agamemnon's wounded status unleashes public plague upon his own camp; in Machiavelli's Prince (Day 2), Renaissance statecraft tries to rationalize force by separating calculated fear from reckless hatred.",
                    "Yet Shakespeare's Macbeth (Day 3) and Euripides' Medea (Day 5) reveal why rational calculation fractures under pressure: 'vaulting ambition' and humiliated honor know their own ruin and leap anyway. Nietzsche (Day 4) and Blake (Day 6) turn the microscope on suppressed wrath, showing how blocked power mutates into ressentiment and 'soft deceitful wiles'—before Shelley's Ozymandias (Day 7) sets every sovereign boast against the lone and level sands."
                ],
                "crossEraConnections": [
                    "Agamemnon (Day 1) vs. Machiavelli (Day 2): Seizing Chryseis violates Machiavelli's exact rule against plundering subjects, turning authority into fatal hatred.",
                    "Nietzsche (Day 4) vs. Blake (Day 6): Blake's unvoiced wrath watered with tears and smiles is an uncanny poetic miniature of Nietzschean ressentiment.",
                    "Macbeth (Day 3) vs. Ozymandias (Day 7): Both rulers crave enduring sovereignty, yet language and art survive only to expose the emptiness of their grasp."
                ]
            },
            "completed": False
        }
    ]

    craft_notes = [
        {
            "noteNumber": 3,
            "dateBJT": "2026-12-03",
            "category": "Core Philosophical Concepts",
            "title": "Aristotle's Tragic Arc: Hamartia, Hubris & Peripeteia",
            "linkedReadingDay": 3,
            "linkedReadingLabel": "Day 3 — Shakespeare, Macbeth I.vii",
            "notationLegend": "Hamartia (tragic error) -> Peripeteia (reversal) -> Anagnorisis (recognition)",
            "items": [
                {
                    "term": "Hamartia (Tragic Error / Missing the Mark)",
                    "definition": "From Greek archery ('to miss the target'): a pivotal error of judgment or fatal moral misstep by an otherwise great protagonist, rather than mere cartoon villainy.",
                    "effect": "Sustains tragic pity and fear (catharsis) because we watch a lucid human mind choose its own undoing.",
                    "examples": [
                        {
                            "citation": "Aristotle, Poetics XIII / Macbeth I.vii",
                            "quote": "Macbeth names every moral barrier against regicide—then overrides his own conscience."
                        }
                    ]
                },
                {
                    "term": "Hubris (Overweening Pride)",
                    "definition": "Arrogant transgression of moral, human, or cosmic boundaries, often treating others' lives or sacred trust as instruments of ego.",
                    "effect": "Sets up dramatic tension as the protagonist mistakes temporary power for immunity from consequence.",
                    "examples": [
                        {
                            "citation": "Shakespeare, Macbeth I.vii",
                            "quote": "Vaulting ambition, which o'erleaps itself / And falls on the other."
                        }
                    ]
                },
                {
                    "term": "Peripeteia (Reversal of Fortune)",
                    "definition": "A sudden, ironic turn in which an action intended to secure triumph produces its exact opposite.",
                    "effect": "Makes plot structure feel morally inexorable ('even-handed justice') rather than accidental.",
                    "examples": [
                        {
                            "citation": "Shakespeare, Macbeth I.vii",
                            "quote": "...we but teach / Bloody instructions, which, being taught, return / To plague the inventor..."
                        }
                    ]
                }
            ],
            "keyTakeaways": [
                "In seminar essays, avoid translating hamartia lazily as a static 'personality trait'; trace the concrete moment of choice where judgment misfires.",
                "Great tragedy pairs inevitability with surprise: peripeteia strikes hardest when the hero's own safeguard becomes the trap."
            ],
            "readCompleted": False
        },
        {
            "noteNumber": 4,
            "dateBJT": "2026-12-04",
            "category": "Close-Reading & Seminar Craft",
            "title": "Genealogical Critique & Reading Against the Grain",
            "linkedReadingDay": 4,
            "linkedReadingLabel": "Day 4 — Nietzsche, On the Genealogy of Morals I.10",
            "notationLegend": "Surface Claim (What the text says) != Structural Motive (What the rhetoric does)",
            "items": [
                {
                    "term": "Genealogical Method",
                    "definition": "Tracing a seemingly timeless concept ('good,' 'evil,' 'justice') back to the messy historical conflicts and power relations that coined it.",
                    "effect": "Denaturalizes assumptions we take for granted and opens space for philosophical questioning.",
                    "examples": [
                        {
                            "citation": "Nietzsche, Genealogy I.10",
                            "quote": "Traces 'good/bad' vs. 'good/evil' to opposite social standpoints—spontaneous noble affirmation vs. reactive resentment."
                        }
                    ]
                },
                {
                    "term": "Reading Against the Grain",
                    "definition": "Analyzing a text's unstated blind spots, rhetorical pressures, and metaphors rather than merely summarizing its author's declared thesis.",
                    "effect": "Elevates an essay from high-school book report to university-level critical argument.",
                    "examples": [
                        {
                            "citation": "Seminar Move on Day 4",
                            "quote": "Notice how Nietzsche praises noble 'nonchalance' in prose that is itself feverishly polemical and anything but nonchalant."
                        }
                    ]
                },
                {
                    "term": "Defensible Seminar Thesis",
                    "definition": "An interpretive claim about how textual form or conceptual tension works—specific enough that an intelligent reader could plausibly argue otherwise.",
                    "effect": "Gives every close-reading paragraph clear analytical stakes.",
                    "examples": [
                        {
                            "citation": "Weak vs. Seminar Thesis",
                            "quote": "Weak: 'Machiavelli and Nietzsche both write about power.' Strong: 'Whereas Machiavelli treats fear as a stabilizing public tool, Nietzsche exposes how powerless fear mutates into moralizing revenge.'"
                        }
                    ]
                }
            ],
            "keyTakeaways": [
                "Whenever a philosopher claims to unmask everyone else's hidden motives, inspect the metaphors and tone of the unmasker too.",
                "Test every essay thesis with the 'Could a smart peer disagree?' check; if no one could disagree, you are summarizing plot, not arguing."
            ],
            "readCompleted": False
        },
        {
            "noteNumber": 5,
            "dateBJT": "2026-12-05",
            "category": "Rhetorical & Literary Devices",
            "title": "Dramatic Irony, Rhetorical Ethos & Apostrophe",
            "linkedReadingDay": 5,
            "linkedReadingLabel": "Day 5 — Euripides, Medea",
            "notationLegend": "Audience Knowledge > Onstage Listener Knowledge = Dramatic Irony",
            "items": [
                {
                    "term": "Rhetorical Ethos (Credibility & Persona)",
                    "definition": "How a speaker constructs trustworthiness, reasonableness, and shared identity with an audience before making a high-stakes request.",
                    "effect": "Disarms suspicion and recruits listeners as moral allies.",
                    "examples": [
                        {
                            "citation": "Euripides, Medea",
                            "quote": "Medea moves from 'From the house I have come forth, Corinthian ladies' to shared female solidarity ('we women') before asking for silence."
                        }
                    ]
                },
                {
                    "term": "Dramatic Irony",
                    "definition": "A structural gap in which the audience perceives a dark implication or impending catastrophe that onstage listeners do not yet grasp.",
                    "effect": "Charges seemingly calm words with dread and complicity.",
                    "examples": [
                        {
                            "citation": "Euripides, Medea",
                            "quote": "The Chorus promises silence for 'just vengeance,' unaware how horrifically total Medea's vengeance will become."
                        }
                    ]
                },
                {
                    "term": "Apostrophe",
                    "definition": "Turning away from present human listeners to address an absent person, abstraction, or deity directly.",
                    "effect": "Heightens emotional scale from courtroom persuasion to cosmic witness.",
                    "examples": [
                        {
                            "citation": "Homer / Euripides",
                            "quote": "Invoking Apollo ('O Smintheus!') or Themis and Zeus as keepers of broken oaths."
                        }
                    ]
                }
            ],
            "keyTakeaways": [
                "Track pronoun shifts in dramatic speeches: when a speaker slides from 'I' to 'we' and back to 'I,' watch what concession they are extracting.",
                "Dramatic irony implicates us: knowing more than the Chorus makes us feel the weight of every promise made onstage."
            ],
            "readCompleted": False
        },
        {
            "noteNumber": 6,
            "dateBJT": "2026-12-06",
            "category": "Literary Movements & Theory",
            "title": "Romanticism, Contraries & Symbolic Compression",
            "linkedReadingDay": 6,
            "linkedReadingLabel": "Day 6 — William Blake, A Poison Tree",
            "notationLegend": "Neoclassical Order (Reason / Balance) <-> Romantic Vision (Imagination / Psychological Depth)",
            "items": [
                {
                    "term": "Neoclassicism vs. Romanticism",
                    "definition": "Whereas 18th-century Neoclassicism (like Pope's Iliad in Day 1) prized civic order, wit, and balanced heroic couplets, Romanticism (c. 1789-1837) turned toward subjective emotion, rebel critique of tyranny, and visionary imagination.",
                    "effect": "Shifts literary authority from public aristocratic decorum to the inner psyche and radical critique of power.",
                    "examples": [
                        {
                            "citation": "Blake (1794) & Shelley (1818)",
                            "quote": "Pair compressed lyric music with searing critiques of social hypocrisy and imperial hubris."
                        }
                    ]
                },
                {
                    "term": "Symbol vs. Allegory",
                    "definition": "An allegory maps 1-to-1 onto a fixed concept; a literary symbol radiates multiple overlapping meanings at once without exhausting itself.",
                    "effect": "Lets a simple concrete image linger and unsettlingly expand in the reader's mind.",
                    "examples": [
                        {
                            "citation": "Blake, A Poison Tree",
                            "quote": "The 'apple bright' simultaneously evokes Genesis temptation, polished social hypocrisy, and lethal psychological obsession."
                        }
                    ]
                },
                {
                    "term": "Metrical Simplicity as Ironic Counterpoint",
                    "definition": "Setting morally disturbing subject matter in brisk, song-like trochaic/iambic quatrains (AABB rhyme).",
                    "effect": "Produces an eerie, parable-like chill through the clash between childlike cadence and murderous content.",
                    "examples": [
                        {
                            "citation": "Blake, A Poison Tree",
                            "quote": "I was angry with my friend: / I told my wrath, my wrath did end."
                        }
                    ]
                }
            ],
            "keyTakeaways": [
                "Never mistake simple vocabulary or song-like rhyme for simple meaning; Romantic lyrics often hide razor-sharp irony inside nursery-rhyme meter.",
                "When comparing eras, anchor movement labels (Neoclassicism, Romanticism) in concrete formal evidence on the page."
            ],
            "readCompleted": False
        }
    ]

    weekly_craft_quizzes = [
        {
            "weekNumber": 1,
            "dateBJT": "2026-12-07",
            "noteNumbersCovered": [1, 2, 3, 4, 5, 6],
            "status": "Pending",
            "questions": [
                {
                    "id": "Q1",
                    "prompt": "When a poet breaks a line mid-clause without punctuation so syntax spills urgently into the next line, what device is at work?",
                    "options": [
                        {"key": "A", "text": "End-stopped couplet"},
                        {"key": "B", "text": "Enjambment (run-on line)"},
                        {"key": "C", "text": "Terminal aphorism"},
                        {"key": "D", "text": "Allegorical framing"}
                    ],
                    "correctKey": "B",
                    "explanation": "Enjambment carries a phrase across the line-turn without punctuation, creating momentum or surprise across the break.",
                    "sourceRef": "Note #1"
                },
                {
                    "id": "Q2",
                    "prompt": "Machiavelli's phrasing 'whether it be better to be loved than feared or feared than loved' (A -> B : B' -> A') exemplifies which rhetorical figure?",
                    "options": [
                        {"key": "A", "text": "Chiasmus"},
                        {"key": "B", "text": "Apostrophe"},
                        {"key": "C", "text": "Medial caesura"},
                        {"key": "D", "text": "Free indirect discourse"}
                    ],
                    "correctKey": "A",
                    "explanation": "Chiasmus reverses grammatical or conceptual order in the second half of a two-part clause ('loved/feared' -> 'feared/loved').",
                    "sourceRef": "Note #2"
                },
                {
                    "id": "Q3",
                    "prompt": "In Aristotelian tragedy, what does 'peripeteia' describe?",
                    "options": [
                        {"key": "A", "text": "The opening choral hymn praising the city's gods"},
                        {"key": "B", "text": "An ironic reversal of fortune in which an action produces the opposite of its intended outcome"},
                        {"key": "C", "text": "A ruler's hereditary claim to the throne"},
                        {"key": "D", "text": "A concluding rhymed couplet spoken by an actor"}
                    ],
                    "correctKey": "B",
                    "explanation": "Peripeteia is the tragic reversal where deeds meant to secure safety or triumph rebound to undo the agent.",
                    "sourceRef": "Note #3"
                },
                {
                    "id": "Q4",
                    "prompt": "What distinguishes a strong university seminar thesis from plot summary?",
                    "options": [
                        {"key": "A", "text": "It retells every event in strict chronological order."},
                        {"key": "B", "text": "It makes a specific, arguable claim about how textual form or conceptual tension works that an informed peer could contest."},
                        {"key": "C", "text": "It avoids quoting any words from the primary passage."},
                        {"key": "D", "text": "It praises the author's biography without examining rhetoric."}
                    ],
                    "correctKey": "B",
                    "explanation": "A defensible seminar thesis stakes an arguable analytical claim linking form, rhetoric, and meaning.",
                    "sourceRef": "Note #4"
                },
                {
                    "id": "Q5",
                    "prompt": "In Euripides' Medea, why does the Chorus's promise of silence generate 'dramatic irony'?",
                    "options": [
                        {"key": "A", "text": "Because the Chorus speaks in Latin rather than Greek."},
                        {"key": "B", "text": "Because the audience senses the catastrophic scale of Medea's coming vengeance far beyond what the onstage Chorus yet realizes."},
                        {"key": "C", "text": "Because Jason is hiding behind a pillar listening to every word."},
                        {"key": "D", "text": "Because Medea immediately forgets her plan after leaving the stage."}
                    ],
                    "correctKey": "B",
                    "explanation": "Dramatic irony arises when spectators perceive the ominous weight of words and promises whose full consequences onstage characters cannot yet see.",
                    "sourceRef": "Note #5"
                },
                {
                    "id": "Q6",
                    "prompt": "How does a literary 'symbol' (such as Blake's bright poison apple) differ from a rigid one-to-one code?",
                    "options": [
                        {"key": "A", "text": "It radiates multiple layered meanings simultaneously rather than reducing to a single flat label."},
                        {"key": "B", "text": "It can only appear in epic poems over ten thousand lines long."},
                        {"key": "C", "text": "It requires an explicit glossary printed at the bottom of the stanza."},
                        {"key": "D", "text": "It forbids rhyme or regular meter."}
                    ],
                    "correctKey": "A",
                    "explanation": "A literary symbol fuses concrete sensory vividness with rich, non-exhaustive layers of psychological and cultural resonance.",
                    "sourceRef": "Note #6"
                }
            ]
        }
    ]

    monthly_exams = [
        {
            "examNumber": 1,
            "dateBJT": "2026-12-28",
            "unitsCovered": "Units 1–4 (28 Canonical Readings & 24 Craft Notes)",
            "status": "Pending",
            "questions": [
                {
                    "id": "Q1",
                    "prompt": "In Pope's translation of Iliad I, 'Not so Atrides; he, with kingly pride,' uses a sharp pause after 'Atrides;' to spotlight Agamemnon's defiance. What prosodic feature is this?",
                    "options": [
                        {"key": "A", "text": "Medial caesura"},
                        {"key": "B", "text": "Free verse"},
                        {"key": "C", "text": "Unreliable narration"},
                        {"key": "D", "text": "Allegory"}
                    ],
                    "correctKey": "A",
                    "explanation": "A medial caesura introduces a deliberate internal pause mid-line to heighten contrast and command.",
                    "sourceRef": "Unit 1 · Homer & Note #1"
                },
                {
                    "id": "Q2",
                    "prompt": "How does Agamemnon's seizure of Chryseis in Day 1 illustrate the exact political blunder Machiavelli warns against in Chapter XVII?",
                    "options": [
                        {"key": "A", "text": "He shows excessive clemency to Trojan prisoners."},
                        {"key": "B", "text": "By seizing what belongs to others without manifest justification, he crosses from fear into destructive hatred."},
                        {"key": "C", "text": "He delegates military command to a republic of elders."},
                        {"key": "D", "text": "He refuses to consult portents before battle."}
                    ],
                    "correctKey": "B",
                    "explanation": "Machiavelli warns that a ruler can endure being feared only so long as he avoids hatred by abstaining from subjects' property and family.",
                    "sourceRef": "Unit 1 · Homer & Machiavelli"
                },
                {
                    "id": "Q3",
                    "prompt": "Machiavelli's maxim 'men more quickly forget the death of their father than the loss of their patrimony' operates rhetorically as:",
                    "options": [
                        {"key": "A", "text": "An aphorism framing a provocative claim as universal human nature"},
                        {"key": "B", "text": "An apostrophe to the Roman gods"},
                        {"key": "C", "text": "A sonnet volta"},
                        {"key": "D", "text": "Dramatic stichomythia"}
                    ],
                    "correctKey": "A",
                    "explanation": "An aphorism compresses a controversial political observation into a memorable, law-like statement.",
                    "sourceRef": "Unit 1 · Note #2"
                },
                {
                    "id": "Q4",
                    "prompt": "When Macbeth warns that 'we but teach / Bloody instructions, which, being taught, return / To plague the inventor,' he anticipates which tragic pattern?",
                    "options": [
                        {"key": "A", "text": "Pastoral idyll"},
                        {"key": "B", "text": "Peripeteia (ironic reversal in which violence rebounds upon its author)"},
                        {"key": "C", "text": "Comic resolution"},
                        {"key": "D", "text": "Objective detachment"}
                    ],
                    "correctKey": "B",
                    "explanation": "Macbeth foresees the exact Aristotelian reversal (peripeteia) by which regicide destroys the regicide's own peace and security.",
                    "sourceRef": "Unit 1 · Macbeth & Note #3"
                },
                {
                    "id": "Q5",
                    "prompt": "Which pairing best links Nietzsche's psychological concept of 'ressentiment' (Day 4) to a poetic image from Unit 1?",
                    "options": [
                        {"key": "A", "text": "Apollo's silver bow descending openly from Olympus"},
                        {"key": "B", "text": "Blake's unspoken wrath watered in secret fears and sunned with 'soft deceitful wiles'"},
                        {"key": "C", "text": "Chryses openly offering ransom before the Greek assembly"},
                        {"key": "D", "text": "Duncan's virtues pleading like trumpet-tongued angels"}
                    ],
                    "correctKey": "B",
                    "explanation": "Both Nietzsche's ressentiment and Blake's A Poison Tree diagnose hostility denied direct outward release that ferments underground behind deceptive mildness.",
                    "sourceRef": "Unit 1 · Nietzsche & Blake"
                },
                {
                    "id": "Q6",
                    "prompt": "How does Medea construct rhetorical 'ethos' when first stepping out to address the Corinthian women?",
                    "options": [
                        {"key": "A", "text": "She boasts of her royal chariot and threatens Corinth with immediate fire."},
                        {"key": "B", "text": "She acknowledges civic humility, aligns her plight with all wives' vulnerability, and then asks solely for their silence."},
                        {"key": "C", "text": "She reads a royal decree signed by King Aegeus."},
                        {"key": "D", "text": "She speaks exclusively in third-person riddles."}
                    ],
                    "correctKey": "B",
                    "explanation": "Medea wins the Chorus's trust by forestalling charges of pride and building shared solidarity before requesting silence.",
                    "sourceRef": "Unit 1 · Medea & Note #5"
                },
                {
                    "id": "Q7",
                    "prompt": "In Shelley's 'Ozymandias,' why is the framing device ('I met a traveller from an antique land / Who said...') structurally vital to the poem's critique of power?",
                    "options": [
                        {"key": "A", "text": "It proves the speaker visited Egypt personally."},
                        {"key": "B", "text": "It distances the 'King of Kings' behind multiple secondhand voices so the tyrant cannot even command his own narrative."},
                        {"key": "C", "text": "It fulfills the strict rhyme rule of heroic couplets."},
                        {"key": "D", "text": "It conceals the sculptor's identity from censors."}
                    ],
                    "correctKey": "B",
                    "explanation": "Layered mediation (speaker -> traveller -> sculptor -> inscription) formally enacts time's erosion of absolute sovereignty.",
                    "sourceRef": "Unit 1 · Shelley"
                },
                {
                    "id": "Q8",
                    "prompt": "Contrast Pope's heroic couplets (Day 1) with Blake's quatrains (Day 6). What shift in literary history do they illustrate?",
                    "options": [
                        {"key": "A", "text": "From Neoclassical public balance and epic decorum toward Romantic psychological interiority and symbolic compression"},
                        {"key": "B", "text": "From postmodern fragmentation back to medieval Latin liturgy"},
                        {"key": "C", "text": "From prose treatise to courtroom cross-examination"},
                        {"key": "D", "text": "From unrhymed free verse to strict Anglo-Saxon alliteration"}
                    ],
                    "correctKey": "A",
                    "explanation": "Pope exemplifies 18th-century Neoclassical balance, while Blake exemplifies Romanticism's Compressed lyric probing of the psyche.",
                    "sourceRef": "Unit 1 · Notes #1 & #6"
                },
                {
                    "id": "Q9",
                    "prompt": "When reading a philosophical treatise 'against the grain' in a seminar (Note #4), what should a close reader look for?",
                    "options": [
                        {"key": "A", "text": "Typographical errors in the publisher's preface"},
                        {"key": "B", "text": "Tensions between the author's explicit argument and the metaphors, exclusions, or tone doing hidden persuasive work"},
                        {"key": "C", "text": "Whether the author agreed with modern textbook summaries"},
                        {"key": "D", "text": "Only the final sentence of the chapter"}
                    ],
                    "correctKey": "B",
                    "explanation": "Reading against the grain inspects how rhetoric, tone, and unexamined binaries complicate an author's surface thesis.",
                    "sourceRef": "Unit 1 · Note #4"
                },
                {
                    "id": "Q10",
                    "prompt": "Across Homer, Shakespeare, and Euripides, why do tragic protagonists so often destroy what they hold dear?",
                    "options": [
                        {"key": "A", "text": "Because ancient and early modern plays lacked legal courts"},
                        {"key": "B", "text": "Because wounded honor or vaulting ambition treats restraint as humiliation, turning self-assertion into self-ruin"},
                        {"key": "C", "text": "Because they misread prophecies translated from foreign languages"},
                        {"key": "D", "text": "Because their advisors uniformly urge mercy"}
                    ],
                    "correctKey": "B",
                    "explanation": "In Achilles/Agamemnon, Macbeth, and Medea alike, pride experiences yielding as intolerable shame.",
                    "sourceRef": "Cross-Unit Synthesis"
                },
                {
                    "id": "Q11",
                    "prompt": "In 'Ozymandias,' the phrase 'boundless and bare, / The lone and level sands stretch far away' reinforces desolation primarily through:",
                    "options": [
                        {"key": "A", "text": "Alliteration (/b/ and /l/) and sibilance (/s/) stretching the sonic horizon"},
                        {"key": "B", "text": "Stage directions for a tragic chorus"},
                        {"key": "C", "text": "Chiasmus reversing two proper nouns"},
                        {"key": "D", "text": "Genealogical etymology"}
                    ],
                    "correctKey": "A",
                    "explanation": "Paired alliteration ('boundless and bare,' 'lone and level') and sibilance ('sands stretch') acoustically mirror the flat, empty expanse.",
                    "sourceRef": "Prosody & Close Reading"
                },
                {
                    "id": "Q12",
                    "prompt": "Which statement best captures Shelley's paradox about art and political power in 'Ozymandias'?",
                    "options": [
                        {"key": "A", "text": "Art is powerless before military empire."},
                        {"key": "B", "text": "The sculptor's perceptive craft outlives the tyrant's empire, preserving the truth of his arrogance long after his works have vanished."},
                        {"key": "C", "text": "Monuments should never bear inscriptions."},
                        {"key": "D", "text": "Only anonymous oral poetry survives desert climates."}
                    ],
                    "correctKey": "B",
                    "explanation": "While Ozymandias's political empire crumbled to sand, the sculptor's 'mocking' artistic perception still survives on the stone fragments.",
                    "sourceRef": "Unit 1 Capstone"
                }
            ],
            "optionalSynthesisPrompt": "Choose two figures from your readings (for instance, Machiavelli's Prince and Shakespeare's Macbeth, or Euripides' Medea and Shelley's Ozymandias). In 4–6 crisp sentences, argue how each text exposes the hidden fragility of power."
        }
    ]

    # Strict validation checks
    for r in readings:
        assert len(r["vocabulary"]) == 5, f"Day {r['dayNumber']} must have 5 vocab words"
        assert len(r["quiz"]) == 3, f"Day {r['dayNumber']} must have 3 quiz questions"
        assert len(r["textBlocks"]) >= 1, f"Day {r['dayNumber']} must have textBlocks"
        full_text = " ".join(" ".join(b["lines"]) for b in r["textBlocks"]).lower()
        for v in r["vocabulary"]:
            stem = v["word"].lower()[:5]
            assert stem in full_text, f"Vocab word '{v['word']}' not found in Day {r['dayNumber']} passage!"
        if r["isExcerpt"]:
            assert r.get("excerptContext"), f"Day {r['dayNumber']} isExcerpt=True requires excerptContext"
        else:
            assert "excerptContext" not in r or r["excerptContext"] is None, f"Day {r['dayNumber']} isExcerpt=False must omit excerptContext"

    return {
        "readings": readings,
        "craftNotes": craft_notes,
        "weeklyCraftQuizzes": weekly_craft_quizzes,
        "monthlyExams": monthly_exams,
    }


def main() -> None:
    payload = build_payload()
    out_path = pathlib.Path(
        "/home/antigravity/DailyReading/Packages/DailyReadingCore/Sources/DailyReadingCore/Resources/Curriculum_Unit1_Full.json"
    )
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(
        f"Successfully built {out_path.name}: "
        f"{len(payload['readings'])} readings (Days 3-7), "
        f"{len(payload['craftNotes'])} craft notes (#3-6), "
        f"{len(payload['weeklyCraftQuizzes'])} weekly quiz (6 Qs), "
        f"{len(payload['monthlyExams'])} monthly exam (12 Qs)."
    )


if __name__ == "__main__":
    main()
