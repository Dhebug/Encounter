#include "../build/floppy_description.h"

    .zero 

_GameZeroPageEnd     ; Just a label that can be used by modules to know the location of the last of the game zp addresses


    .text

_EndText

#if DISPLAYINFO=1
#ifdef MODULE_MONKEY_KING
#print Remaining space before loader = (FLOPPY_LOADER_RESIDENT_ADDRESS - *)
#elif MODULE_GAME
//#print Remaining space = ($9900 - *)
#print Remaining space = ($9b00 - * - 256)    // Experimental
#else
#print Remaining space = ($9800 - *)
#endif
#endif

;_free_to_use_text = osdk_end+1 ; *+256

    .bss
; XA 2.0 auto-chains .bss to start right after the whole .text section (the
; on-demand library modules included), so no explicit "* = end-of-text" marker
; is needed. The natural .bss run below (stack) lands above the code; the
; explicit "* = $XXXX" overlay/screen placements further down take over from
; there and are left untouched by the auto-chaining.
_StartBSS

#define OSDK_CUSTOM_STACK 
osdk_stack                  .dsb 256      ; We move the stack in overlay memory
osdk_endstack

#ifdef MODULE_SPLASH
;_LabelPicture0               ; Not actually used, the source images are directly used instead of allocating a buffer for the non shifted image
_LabelPicture1	.dsb 2960     ; Severn Software logo: 215x51    -> 40*51=2040
_LabelPicture2	.dsb 2960     ; Defence Force logo: 216x74      -> 40*74=2960
_LabelPicture3	.dsb 2960
_LabelPicture4	.dsb 2960
_LabelPicture5	.dsb 2960

_HiresLineLow   .dsb 200    ; Contains all the combination of X*40 to access specific scanlines
_HiresLineHigh  .dsb 200    ; Similar to _gTableMulBy40Low/High, but that one was limited to 128 scanlines

_CosTableTimes40 .dsb 256   ; Vertical scanline offset cos table for reflection distorton
#endif


#ifdef MODULE_OUTRO
_ThirdImageBuffer    .dsb 6000   ; A third buffer that can store a full image
#endif


#ifdef MODULE_GAME
* = $B400+8*32
_TextCharsetSpace

* = $B400+8*48
_TextCharsetNumbers

* = $B400+8*65
_TextCharsetUpperCaseLetters

* = $B400+8*97
_TextCharsetLowerCaseLetters
#endif

#ifdef MODULE_INTRO
_ImageBuffer2           .dsb 40*200
_OOPS2                  .dsb 32       ; TOD: Apparently there's a bug in the depacking code which sometimes depacks too much (by about 18 bytes)
_CompressedTitleImage   .dsb LOADER_PICTURE_TITLE_SIZE_COMPRESSED
_UnCompressedGameTitle  .dsb LOADER_PICTURE_GAME_TITLE_SIZE_UNCOMPRESSED
_free

* = $9800             ; STD charset for HIRES mode: 1024 bytes
_STD_Charset
#else
* = $9800+256+256+256         ; STD charset for HIRES mode: 1024 bytes

; Contains all the combinations of 6 pixels patterns shifted by 0 to 5 pixels to the right.
; Each entry requires two bytes, and each need to be merged to the target buffer to rebuild
; the complete shifted graphics
_gShiftBuffer         .dsb 64*2*6           ; 768 bytes
.assert osdk_endstack<=_gShiftBuffer, "Stack is overlapping BSS content"
#endif

* = $9C00+256+256             ; ALT charset for HIRES mode: 1024 bytes
;_free_to_use_9c00
_gTableModulo6        .dsb 256           ; Given a X value, returns the value modulo 6 (used to access the proper pixel in a graphical block)
_gTableDivBy6         .dsb 256           ; Given a X value, returns the value divide by 6 (used to locate the proper byte in a scanline)

* = $A000             ; Top of the HIRES screen: 8000 bytes
_HIRES_MEMORY_START

* = $B400             ; STD charset for TEXT mode (the 256 first bytes are not displayable)
_Attribute_TEXT       .dsb 1        ; Contains the attribute to switch to TEXT mode
_free_to_use_b401     .dsb 255

* = $B800             ; ALT charset for TEXT mode (the 256 first bytes are not displayable)
; Contains all the combination of X*40 to access specific scanlines
_gTableMulBy40Low     .dsb 128
_gTableMulBy40High    .dsb 128
#ifdef MODULE_GAME
* = $B800+8*" "       ; STD charset for " "
_gAltCharSpace        .dsb 8
_maybe_free_to_use    ; Need to check

* = $B800+8*"0"        ; STD charset for "0123456789:"
_g7DigitDisplayChars  .dsb 8*11

* = $B800+8*59        ; STD charset for ";<=>?@"
_gArrowCharacters     .dsb 8*6
_maybe_free_to_use_2  ; Need to check
#else
_maybe_free_to_use    ; Need to check
#endif

* = $BB80             ; Top of the TEXT screen: 1120 bytes
_TEXT_MEMORY_START
_Attribute_HIRES      .dsb 1        ; Contains the attribute to switch to HIRES mode
_TemporaryBuffer479   .dsb 479      ; Can be used as a temporary scratch pad for operations like clean update of the inventory display

* = $BB80+40*16
_TEXT_BOTTOM_VIEW__START

#ifndef KERNEL_RESIDENT
* = $BFE0                           ; The 32 bytes of RAM between the end of the screen and the start of the ROM
_32_Bytes_BufferStart
_gScore                 .dsb 2         ; Current highscore for the player
_gAchievements          .dsb 7         ; Enough for 7*8=56 achievements  @bitset achievement
_gAchievementsChanged   .dsb 1         ; Set to 1 to indicate the game that the achievements have changed and need to be resaved  @bool
_gGameOverCondition     .dsb 1         ; Used to store the way the player exited the game  @enum game_over_condition
_gKeyboardLayout        .dsb 1         ; QWERTY / AZERTY / QWERTZ  @enum KeyboardLayout
_gMusicEnabled          .dsb 1         ; 0 or 255  @bool
_gSoundEnabled          .dsb 1         ; 0 or 255  @bool
_gJoystickType          .dsb 1         ; See enum in lib.h (0=JOYSTICK_INTERFACE_NOTHING, ijk/pase/telestrat/opel/dktronics)  @enum JoystickInterface

; Note: These need to stay in this order, the "menu_option" variable is used to access the right score depending of the game mode
_gMonkeyKingSlowBestScoreBCD    .dsb 2        ; Best score (slow mode) of the player in the handheld minigame (BCD format) @bcd-be
_gMonkeyKingFastBestScoreBCD    .dsb 2        ; Best score (fast mode) of the player in the handheld minigame (BCD format) @bcd-be
_gMonkeyKingSlowSessionBest     .dsb 2        ; Best score (slow mode) of the player in that session (normal format)
_gMonkeyKingFastSessionBest     .dsb 2        ; Best score (fast mode) of the player in that session (normal format)
_32_Bytes_BufferRemaining
#endif // !KERNEL_RESIDENT

* = $C000             ; Start of the ROM/Overlay ram

; Screeen is in $A000 = %10100000 00000000
; Buffer is in  $C000 = %11000000 00000000 -> Same address, +8192 bytes
#ifdef MODULE_GAME
_ImageBuffer          .dsb 40*128   ; 128 lines of HIRES
_ImageBufferEnd       .dsb 40*8     ; an extra 8 lines to make things more practical with the redefined characters
_SecondImageBuffer    .dsb 40*128   ; A second buffer that can store a full image
_ArkosMusic           .dsb MUSIC_OVERLAY_BUFFER_SIZE     ; 1700 bytes for the dynamic loading of musics (largest: 1587 bytes so far)
_gFont12x14           .dsb 2660     ; 95 characters (from space to tilde), each is two byte large and 14 lines tall = 2660 bytes
_gFont12x14Width      .dsb 95       ; Width (in pixels) of each of the 95 characters in the 12x14 font
_gInputBuffer         .dsb 40
_gPrintMessageBackground .dsb 40    ; Temporary storage for the input field to restore whatever was displayed on screen

; Per-call bubble state — overwritten by each WHITE_BUBBLE/BLACK_BUBBLE handler invocation
; (each call processes up to MAX_BUBBLE bubbles in one go: outline → fill → text → blit).
_BubblesWidth     .dsb MAX_BUBBLE   ; Outline width of each bubble (pixels) — used by the fill pass
_BubblesByteWidth .dsb MAX_BUBBLE   ; Outline width of each bubble (bytes)  — used by the blit pass
_BubblesX         .dsb MAX_BUBBLE   ; X position of each bubble (byte column on the HIRES window)
_BubblesY         .dsb MAX_BUBBLE   ; Y position of each bubble (scanline)

; Persistent bubble list — accumulated across all bubble-draw calls in a scene so the LoadScene refresh 
; path can recover them from HIRES even when the scene has multiple WHITE_BUBBLE/BLACK_BUBBLE commands separated by WAITs.
MAX_BUBBLE_TOTAL = 8
_BubbleListX     .dsb MAX_BUBBLE_TOTAL ; Left position
_BubbleListY     .dsb MAX_BUBBLE_TOTAL ; Top position
_BubbleListWidth .dsb MAX_BUBBLE_TOTAL ; Width in bytes (the height is a fixed 17 scanlines tall)
_BubbleCount     .dsb 1                ; Total number of bubbles that need to be repainted 
_BubbleScene     .dsb 1                ; Copy of gCurrentLocation at the time the bubbles were drawn

; Minigame overlay information
_SavedData1 = _ImageBuffer
_SavedData2 = _SavedData1+3040
_SavedData3 = _SavedData2+1792
_Minigame   = _SavedData3+960

; Mixtape overlay information
_Mixtape = _ImageBuffer

#endif

#ifdef MODULE_INTRO
_ImageBuffer                .dsb 40*200   ; 200 lines of HIRES
_TypewriterMusic            .dsb LOADER_MUSIC_TYPEWRITER_SIZE   ; 921 bytes
_OOPS                       .dsb 32       ; TOD: Apparently there's a bug in the depacking code which sometimes depacks too much (about 18 bytes)
_CompressedOfficeImage      .dsb INTRO_PICTURE_PRIVATE_INVESTIGATOR_SIZE_COMPRESSED
_CompressedTypeWriterImage  .dsb INTRO_PICTURE_TYPEWRITER_COMPRESSED

#endif

#ifdef MODULE_SPLASH
_ImageBuffer                .dsb 40*200   ; 200 lines of HIRES
#endif

#ifdef MODULE_OUTRO
_ImageBuffer                .dsb 40*200   ; 200 lines of HIRES
_TypewriterMusic            .dsb LOADER_MUSIC_TYPEWRITER_SIZE   ; 921 bytes
_SecondImageBuffer          .dsb 40*128   ; A second buffer that can store a full image
_gInputBuffer               .dsb 40
#endif

#ifndef KERNEL_RESIDENT
; Audio system loop buffers (used by all four modules)
_PsgPlayLoopCount	    .dsb 10      ; 10 levels of loops
_PsgPlayLoopPosition    .dsb 10      ; 10 levels of loops
#endif

// Commented out because this overwrites the loader
//#define OSDK_CUSTOM_STACK 
//osdk_stack                  .dsb 256      ; We move the stack in overlay memory
_free_to_use_overlay

;* = FLOPPY_LOADER_ADDRESS = $fa00
; _DiskLoader

// Check that module overlay data does not overlap the loader's resident section
#ifdef FLOPPY_LOADER_RESIDENT_ADDRESS
.assert _free_to_use_overlay <= FLOPPY_LOADER_RESIDENT_ADDRESS, "Module overlay data exceeds FLOPPY_LOADER_RESIDENT_ADDRESS and will overwrite the loader"
#endif

// Some sanity checking
#ifdef MODULE_GAME
.assert LOADER_MUSIC_SUCCESS_SIZE <= MUSIC_OVERLAY_BUFFER_SIZE, "Success music is larger than its reserved buffer"
.assert LOADER_MUSIC_VICTORY_SIZE <= MUSIC_OVERLAY_BUFFER_SIZE, "Victory music is larger than its reserved buffer"
.assert LOADER_MUSIC_GAME_OVER_SIZE <= MUSIC_OVERLAY_BUFFER_SIZE, "Game over music is larger than its reserved buffer"
#endif // MODULE_GAME
