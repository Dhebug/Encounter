# Localization

- [Localization](#localization)
  - [Localization in Encounter](#localization-in-encounter)
    - [osdk\_config.bat](#osdk_configbat)
    - [floppy builder script](#floppy-builder-script)
    - [Text](#text)
    - [Character set](#character-set)
    - [Fonts](#fonts)
    - [Images](#images)
    - [Things to take care of](#things-to-take-care-of)
  - [Translation volume](#translation-volume)
    - [Cost estimate](#cost-estimate)
    - [Selective build](#selective-build)
  - [New languages](#new-languages)
    - [The numbers](#the-numbers)
    - [Easy](#easy)
    - [Difficult](#difficult)
    - [Possible but with limitations](#possible-but-with-limitations)
    - [Impossible](#impossible)

## Localization in Encounter

Don't expect industry standard localization tools with translation memory: You will have to edit source files to change or add text.

That being said, there is a system in place to facilitate things:

### osdk_config.bat

The configuration file has two environment variables used to help with localization:

* BUILD_LANGUAGES contains a comma separated list of the country codes of all the version to build
* TEST_LANGUAGE contains the country code of the version to run

This is the current default, which builds the English and French versions, and runs the French one
> SET BUILD_LANGUAGES=EN,FR  
> SET TEST_LANGUAGE=FR  

If not specified, the default version on the game is English.

This allows partial localization to still work, so it can be done incrementally: The parts with #ifdef LANGUAGE_xx will be used when available, and the default code path will use the #else if not availale. 

### floppy builder script

The FloppyBuilder system uses a text file providing the list of all the files required to build a version.

The system has been slightly expanded by using a **master file** containing conditional commands to select various versions a file

Example: Here we can select a different bitmap font for French (using accentued characters)
> #ifdef `LANGUAGE_FR`  
> AddFile ..\build\files\font_6x8_mystery_fr.fnt  
> #else `// LANGUAGE_EN`  
> AddFile ..\build\files\font_6x8_mystery.fnt  
> #endif  

### Text

The localization of texts follows the same principe.

As much as possible, texts have been extracted in their own files called xxxx_text, and you can find all the places where localization should happe by searching for the LANGUAGE_EN

Example:

>;  
>; Leaderboard  
>;  
>#ifdef `LANGUAGE_FR`   
>_Text_Leaderboard                .byt 16+1,3,"            Classement",0  
>#else `// LANGUAGE_EN`  
>_Text_Leaderboard                .byt 16+1,3,"            Leaderboard",0  
>#endif  

### Character set

The Oric computers only have 96 displayable characters (standard 7bit ASCII from 32 to 127), which is insufficient to encode all the accents and special characters used in various languages.

The usual method is to sacrifice some characters (like the unused punctuation or symbols like {|}@£...) and redefine them so they appear as different characters.

This works perfectly, but it's relatively uncomfortable to have to type "|tre" instead of "être" or "mang{" instead of "mangé".

To solve this issue, it is possible to define substitution strings rules for each language.

For French, the current mapping is the following:

>#ifdef LANGUAGE_FR  
>#pragma osdk replace_characters : é:{ è:} ê:| à:@  
>#endif  

and empty "#pragma osdk replace_characters" cancels the replacement rule.

> Note: While trying to implement additional language, some limitations were found and the system had to be tweaked to fix a chicken and egg problem in the way the files are processed, so there's now a new version of Link65 and while that syntax is still supported there is a new one that solves the problem:
>
> #pragma osdk replace_characters_if LANGUAGE_FR : é:{ è:} ê:| à:@ î:i ô:^   
> #pragma osdk replace_characters_if LANGUAGE_NO : æ:{ ø:} å:| Æ:A Ø:O Å:A é:e

### Fonts

The game uses a number of fonts, some hand modified, but some are just standard TTF rendered without anti-aliasing.

- The "Handwritten note" uses "Segoe Print" size 8
- The "Tombstone" uses "Century Gothic" size 10
- The label on the bottom of the polaroid frames in the achievements is "Segoe Print" size 20, bold, in vector resized to fit
- The "THE END" text uses Haettenschweiler with reduced kerning, is then sheared vertically, the top half of each later filled in dark gray and color reduced with Burkes error diffusion method  
- The "A 8-Bit Noir Adventure" subtitle uses "Britanic Bold" in italics
- The Typewriter font in the trailer is "Another Typewriter"
- Elements on the final page of the trailer use "Spartan Black" italics

### Images

The game contains a certain number of images that have text that needs translating.

The method is similar as for the fonts, with multiple versions of the image with _fr, _no, etc... and the asset building script converts and include the proper one.

Here is a list of the images and the actual text they contain:

- Tombstone: "Anyway, what I gave to the Oric community was always smaller than what I took for myself"
- Newspaper: "STILL MISSING" and "SAVED!!!"
- Rough map: "check / tunnel / Church / Market / PARK HERE / 2 HOURS MAX!"
- Outro sequence photos: "MANOR / MISSING/ RESCUED"
- Girl rescued: "THANK YOU!!!"
- End logo "THE END"
- Handwritten note: "Hi son,I moved all your dangerous stuff into the basement's safe. Ask mum for the key if you need anything but be careful and put them back when you are done with your experimentsI don't want the house to burn down! Dad"
- Chemistry recipes: "See chap 3, p237
If you mix saltpetre and sulfur you get gunpowder. Put it in a container, add
a fuse and you get explosives! / page 385 / Acid acts slowly and thus must be contained for the duration of the dissolving process.  Use of protective equipment is recommended" + "petrol?" "metallic?"

That one is not translated but probably should have been

- Thug: "NOW YOU DIE!"

### Things to take care of
Most of the screen layout is decided in the source files, so a translation that reads well can still break the display or the parser.

**Color codes are spaces**: in the intro pages, the help page and the menus, a word is highlighted by putting an ink color code (0 to 7) in front of it, and another one after it to go back to the normal color:

>.byt "Dernier mot:",4,"Merci beaucoup",0,"d'avoir",TEXT_CRLF

Each code takes one character cell and shows as a space, so it replaces the space between two words. When the word order changes in the translation, the codes must move with the highlighted words, else the color no longer follows the word. Don't add a space next to a code: it would show as a double space.

**Lines are laid out by hand**: the intro pages end each line with TEXT_CRLF and center it with leading spaces. A translated page must be cut into lines and centered again, within the 40 columns of the screen, counting the color codes as columns.

**Status messages are 38 characters maximum**: INFO_MESSAGE and KEYPRESS_MESSAGE print one line starting at column 2, and nothing checks the length: a longer message runs onto the next line of the screen. Some French and Norwegian messages already use 37 and 38 characters.

**Speech bubbles are placed in pixels**: each `_BUBBLE_LINE(x,y,yoffset,"text")` is one line of a bubble, drawn at a fixed position on the picture with the proportional Palatino font. A longer translation can run off the picture or cover what the bubble is about, so every bubble must be checked on screen, and its lines rebalanced or moved. The font has kerning pairs per language in display.s.

**Item names carry two markers**: in `"a$_mixtape"`, the article before the `$` is removed when the item is shown in the inventory, and the word after the `_` is the keyword: the word highlighted by SHIFT, and the word the parser matches.
- The keyword must be a single word that can be typed
- Two items that can be reachable at the same time (in the same place, or in the inventory) must not have the same keyword: the parser stops at the first item whose whole keyword matches, so the other one cannot be typed
- The same name is used in the "I can see ..." list and, without its article, in the inventory, so it must read correctly in both. In German, the sentence starting the list must not change the article ("Ich sehe einen ..." would)
- Scripts replace the description of some items during the game (drugged meat, ...): each version needs its markers

**The vocabulary** is in game_data.c:
- The first word of each action is the one shown in the menu and on the help page, the others are synonyms
- The player types accented letters as the plain letter, so keywords are matched without their accents: two keywords that only differ by an accent become the same word
- The single letter shortcuts (N, S, E, W, U, D, X) stay at the end of the list, so the full words come first in the menu

**Stand-in characters**: the `replace_characters_if` rules (see [Character set](#character-set)) are at the top of each file containing translated text, and a new language needs its rule in each of them: display.s, game_text.s, game_utils.s, intro_text.s, mixtape_main.s, outro_text.s, score.s and splash_utils.s. A letter without a rule cannot be shown.

**Memory**: the game text shares the main memory of the game module with the code, and the margin is small (see [The numbers](#the-numbers)).


## Translation volume
Word counts of the English source, measured in December 2026 (version 1.6.0).

The game counts are the words in the string literals of the English branches (the `#else` after `LANGUAGE_FR` / `LANGUAGE_NO`), so every text the player can see is included, and code is not.

| Part | Source | Words |
|-|-|-:|
| Game: scenes, items, messages, scripts | code/game_text.s | 2,385 |
| Game: intro, manual pages, attract mode | code/intro_text.s | 492 |
| Game: outro, credits, leaderboard | code/outro_text.s | 438 |
| Game: achievements | code/score.s | 159 |
| Game: settings menu | code/splash_utils.s | 71 |
| Game: vocabulary (verbs) | code/game_data.c | 25 |
| Game: mixtape and other | mixtape_main.s, game_utils.s, outro_main.c | 12 |
| **Game total** | | **3,582** |
| Text drawn in images (see [Images](#images)) | graphics | ~150 |
| Game launcher UI | GameLauncher.rc | ~100 |
| ReadMe | ReadMe.txt | 1,347 |
| Web page: description | www_defenceforce/pages/games/encounter/encounter_en.txt | 208 |
| Web page: manual | manual_en.txt | 2,230 |
| Web page: help | help_en.txt | 1,568 |
| Web page: press kit | presskit_en.txt | 784 |
| Steam store: short description, About This Game, system requirements | store page | 1,323 |
| Steam achievements: 52 names and descriptions | Steamworks | ~400 |

Not counted:

- The media reviews page (2,314 words): quotes from third parties, which normally stay in their original language
- The itch.io page, which can reuse the Steam texts
- Version History.txt, which is only in English

The French version of the game has 4% fewer words than the English one but 6% more characters, and the Norwegian one 8% fewer words and 3% fewer characters.

Memory: the text of game_text.s is in the main memory of the game module. English uses 12,576 characters, French 13,589: the 1,013 extra characters match the difference in free memory between the two builds (1,746 bytes free in English, 741 in French).

### Cost estimate

Published prices of game localization services and freelance translators, for English to German, in December 2026:

- Translation: from about €0.08 per word (freelancers, budget services) to €0.16 (store and marketing copy), with most agencies between €0.10 and €0.14
- Machine translation post-editing (a translator corrects a machine translation): about a quarter cheaper than a full translation
- Linguistic testing (checking the translation in the running game): €30 to €55 per hour
- Other languages: Russian is usually cheaper (around €0.06 to €0.09), Dutch and the Nordic languages often more expensive (up to €0.17)

| Part | Words | At €0.08 | At €0.12 | At €0.16 |
|-|-:|-:|-:|-:|
| Game, text in images, launcher | 3,832 | €307 | €460 | €613 |
| ReadMe | 1,347 | €108 | €162 | €216 |
| Web pages (description, manual, help, press kit) | 4,790 | €383 | €575 | €766 |
| Steam store page and achievements | 1,723 | €138 | €207 | €276 |
| **Translation total** | **11,692** | **€936** | **€1,404** | **€1,871** |

Linguistic testing adds €180 to €330 for 6 hours (about three playthroughs), so a complete localization in one language costs roughly **€1,100 to €2,200**.

Notes:

- These are published starting prices; an actual quote depends on volume, repetitions and content
- The game alone (without web pages, ReadMe and Steam) is about €300 to €600
- The demo disk is built from the same text files as the full game, with only a few demo-specific blocks, so a translation of the demo is in practice a translation of almost all the game text

### Selective build

Since testing things gets frustrating when you have to go through a sequence of irrelevant things before accessing what you want, the system allows disabling a number of things.

You can edit **params.h** and comment out a bunch of defines to enable or disables parts of the game and intro.

## New languages

The limitations of the system (screen resolution, memory, storage, ...) makes it harder to translate the game in some other languages:

- The Oric TEXT mode is 40x28 characters, but in practice the width oftens reduces to less than 40 due to color attributes and in-game UI decoration
- The Oric has two hardware character sets containing only 96 visible characters: Values 0 to 31 are just invisible control codes, and values over 128 are the same but shown video inverted
- The character matrix is only 6x8 pixels, which works ok for standard ASCII upper case and lower case, but gets tricky when you want to add accents, and makes it pretty much impossible to represent Asian languages
- The game can only use 64KB of RAM and 380KB of Storage

So based on these elements, let's look at the feasibility of localizing the game in various languages

### The numbers

- **Spare characters**: the game text never uses these 11 symbols of the standard character set: `# = @ [ ] ^ { | } ~` and the backquote. They are the slots available to draw extra letters on, with the `replace_characters_if` stand-ins. French uses seven of them (`{ } | @ ^ [ ]` for é è ê à ô â û, while ç, î, ù and the accented capitals are written without accent), Norwegian three (`{ } |` for æ ø å, with Æ Ø Å written A O A).
- **Memory**: the text of game_text.s sits in the main memory of the game module. English uses 12,576 characters and leaves 1,746 bytes free, so a new language can be at most about 13% longer (in characters) than the English before something else has to be made smaller. French is 8% longer, Norwegian 3% shorter.
- **Typing**: the parser matches an accented letter with the plain letter typed by the player, so the Latin-script languages need no keyboard changes. The settings offer QWERTY, AZERTY and QWERTZ.
- **Fonts**: each language needs its own version of the 6x8 "mystery" font, the 6x8 typewriter font and the Palatino font of the speech bubbles, plus the kerning pairs of the bubble font.

| Language | Letters to add (lower case) | Capitals | Spare slots used |
|-|-|-|-:|
| Dutch | none (ë and ï are rare) | - | 0 |
| Danish | æ ø å, the same as Norwegian | written A O A, like Norwegian | 3 |
| Swedish | å ä ö (å already exists for Norwegian) | written A A O | 3 |
| Italian | à è é ì ò ù | È is common ("È" = "it is") | 7 |
| Spanish | á é í ó ú ñ ü, plus ¿ and ¡ | rare, can be written without accent | 9 |
| German | ä ö ü ß | Ä Ö Ü are common at the start of nouns (Öl, Äpfel) | 7 |
| Polish | ą ć ę ł ń ó ś ź ż | Ł Ś Ż are common at the start of words | 9 to 12 |
| Portuguese | á â ã à ç é ê í ó ô õ ú | rare | 12 |

### Easy

These should be relatively easy:

- Dutch: no new letters
- Danish: the Norwegian letters and fonts can be reused
- Swedish: three letters, one of them already drawn for Norwegian
- Italian: seven letters
- Spanish: nine characters out of the eleven spare slots, including the ¿ and ¡ (assuming the special characters can be made)

### Difficult

- German: the letters are not a problem, the length is: German translations usually come out much longer than English (long compound words), and the memory only allows about 13% more. It needs a very tight translation, or more free memory in the game module.
- Polish: needs most or all of the spare slots, and usually comes out longer than English.
- Portuguese: twelve accented letters is more than the spare slots, and ç and ã are too frequent to be written without their marks ("não", "ação"). It needs to reuse some punctuation or other rarely used characters.

### Possible but with limitations

Cyrillic languages are technically possible on the Oric as proven with the Pravetz 8D, but would that result in some easy to read texts, no idea.

- Russian
- Ukrainian

Both have 33 letters, in upper and lower case. Eleven Russian capitals look like Latin capitals (А В Е К М Н О Р С Т Х) and seven lower case letters like Latin lower case letters (а е о р с у х), so about 48 new letters must be drawn. That replaces most of the Latin alphabet: the 52 Latin letters and 11 spare slots give 63 positions. Words that must stay in Latin letters (Oric, QWERTY, ...) would need the letters they use to be kept. Typing needs a Cyrillic keyboard mapping in the input code.

### Impossible

- Chinese: thousands of different characters, which need a much larger grid than 6x8 to be readable
- Korean: each syllable is a block combining two or three letters (jamo), which does not fit in 6x8
- Japanese: a text in kana only would be technically possible (the MSX computers showed hiragana and katakana with 6x8 characters in their 40-column mode), but it would replace the whole Latin set, and a text without kanji is hard to read for adults
