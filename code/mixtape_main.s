
#include "params.h"
#include "game_enums.h"
#include "../build/floppy_description.h"

#pragma osdk replace_characters_if LANGUAGE_FR : é:{ è:} ê:| à:@ î:i ô:^ ç:c Ç:C â:[ ù:u û:] Ê:E É:E
#pragma osdk replace_characters_if LANGUAGE_NO : æ:{ ø:} å:| Æ:A Ø:O Å:A


	.zero

* = _GameZeroPageEnd

total_volume     .dsb 1
fast_forward     .dsb 1      ; MATRIX_KEY_RIGHT while fast forwarding, else 0

; From digits_bcd to zero_init_end: cleared when the module starts
digits_bcd       .dsb 2      ; The 4 digits of the tape counter encoded in BCD format for quick display
digits_ticks     .dsb 1      ; IRQ ticks counted towards the next change of the digits
step_ticks       .dsb 1      ; IRQ ticks counted towards the next step of tape
last_vbl         .dsb 1      ; _VblCounter at the previous pass, to count the ticks a slow pass missed
tape_reverse     .dsb 1      ; 0 on side A, 255 on side B (auto-reverse)
right_spool_fill .dsb 1      ; Tape on the right spool, 0-33: the left spool holds the rest
spool_phase      .dsb 2      ; A 2.6 accumulator for each spool: The 2 top bits are the animation frame to use, the bottom 6 bits are for the variable speed increase over time
zero_init_end

; Set to 255 when the module starts, to force the first draw
spool_frame      .dsb 2      ; Frame on screen, optimization to avoid redrawing a spool that did not change since last frame update
band_left_fill   .dsb 1      ; Tape on the left spool for the band on screen

band_edge_end    .dsb 1      ; Pixel after the gap's left edge drawing (its first pixel is negative when under the left spool)
band_row        .dsb 1      ; Row of the edge drawings, then the gap pixels of the left edge
band_tape        .dsb 1      ; Pixels of the left tape pack still to draw before the gap on this row
band_gap         .dsb 1      ; Gap pixels still to draw on this row
band_byte        .dsb 1      ; Screen byte being assembled

.assert * <= LOADER_BASE_ZERO_PAGE, "The mixtape zero page variables are overlapping the loader ones"


	.text

_main
.(
    ; Some inits: the counter, the side and the spools start from zero...
    ldx #zero_init_end-digits_bcd-1
    lda #0
clear
    sta digits_bcd,x
    dex
    bpl clear
    ; ...and X is now 255, which forces the first draw of the spools and the band
    stx spool_frame+0
    stx spool_frame+1
    stx band_left_fill
    jsr _ResetSpools

    ; Print a message
    lda #16+5         ; Magenta paper
    ldx #<TextIntro
    ldy #>TextIntro
    jsr _PrintMessage

    ; Make sure all the visuals are correct from the first frame
    jsr _UpdateVisuals

    ; Blink direction arrows to tell the user the player is busy doing stuff
    jsr _BlinkArrows

    ; Wait until no key is pressed
    jsr _WaitReleasedKey

player_loop
    ; Let's play SIDE A
    lda #16+4         ; Blue paper
    ldx #<TextSideA
    ldy #>TextSideA
    jsr _PrintMessage

    jsr _XorRightArrow            ; Highlight the |> playing arrow  
    ldx #LOADER_MUSIC_MEDLEY_A    ; Load the music in the buffer at the end of the module
    jsr _LoadAndPlay              ; tape_reverse is 0: the tape runs forward
    jsr _XorRightArrow            ; Switch off the |> playing arrow
    dec tape_reverse              ; 0 -> 255: auto-reverse for side B

    ; Let's play SIDE B
    lda #16+2         ; Green paper
    ldx #<TextSideB
    ldy #>TextSideB
    jsr _PrintMessage

    jsr _XorLeftArrow             ; Highlight the <| playing arrow   
    ldx #LOADER_MUSIC_MEDLEY_B    ; Load the music in the buffer at the end of the module
    jsr _LoadAndPlay              ; tape_reverse is 255: the tape runs the other way
    jsr _XorLeftArrow             ; Switch off the <| playing arrow
    inc tape_reverse              ; 255 -> 0: forward again for side A

    jmp player_loop               ; Go back to side A
.)

_PrintMessage
.(
    sta _param0   ; Paper color
    tya 
    pha
    txa 
    pha
    ; Erase whatever is in the description and inventory area
    jsr _ClearMessageAndInventoryWindow   

    ; Print a message
    pla
    sta _param0+0
    pla
    sta _param0+1
   
    jmp _PrintDoubleHeightMessage
.)


TextIntro
#ifdef LANGUAGE_FR
    .byt "Ça marche !",0
#elif defined(LANGUAGE_NO)
    .byt "Den virker!",0
#else
    .byt "It works!",0
#endif

TextSideA
#ifdef LANGUAGE_FR
    .byt "La première face...",0
#elif defined(LANGUAGE_NO)
    .byt "Første side...",0
#else
    .byt "The first side...",0
#endif


TextSideB
#ifdef LANGUAGE_FR
    .byt "L'autre côté...",0
#elif defined(LANGUAGE_NO)
    .byt "Den andre siden...",0
#else
    .byt "The other side...",0
#endif


; X=file ID
_LoadAndPlay
.(
    stx _LoaderEntryIndex

    ; Stop the music if it was running, and load at the normal IRQ speed
    jsr _EndMusic
    jsr _NormalSpeed

    ; Load the file from disk
    lda #<_MusicTrackBuffer
    sta _LoaderAddressLow
    lda #>_MusicTrackBuffer
    sta _LoaderAddressHigh
    jsr _LoadFileFromDirectory

    ; Start the player
    lda #1+2+4+8+16+32+64     ; All the three channels and the noise are used
    sta _MusicMixerMask
    lda #<_MusicTrackBuffer
    sta _param0+0
    lda #>_MusicTrackBuffer
    sta _param0+1
    jsr _StartMusic
    jsr _ResetSpools

playing_side
    jsr _UpdateVisuals
    jsr _UpdateFastForward

    ; Any key other than the right arrow stops the tape
    jsr _ReadKeyNoBounce
    beq no_key
    cpx #KEY_RIGHT
    bne quit_module
no_key
    lda _MusicEvent
    beq playing_side
    rts

quit_module
    pla
    pla
    ; Stop the music
    jsr _NormalSpeed
    jmp _EndMusic
.)



; Fast forward: while the right arrow (or the joystick right) is held down, the IRQ runs FAST_FORWARD_SPEED times faster,
; so the music and everything synchronized on _WaitIRQ (spools, counter, VU meter) speed up together.
#define FAST_FORWARD_SPEED  4     // How many times faster the IRQ runs while the right arrow is held down

_UpdateFastForward
.(
    lda _KeyBank+4
    and #MATRIX_KEY_RIGHT
    cmp fast_forward
    bne set_speed
    rts                              ; Same state as the previous frame

+_NormalSpeed
    lda #0
set_speed
    sta fast_forward
    sta _MusicOctaveUp               ; The music also plays one octave higher while fast forwarding
    tax
    beq set_normal
    ldx #<(IRQ_TIMER_200HZ/FAST_FORWARD_SPEED)
    lda #>(IRQ_TIMER_200HZ/FAST_FORWARD_SPEED)
set_timer
    stx $306                         ; VIA timer 1 latch: used from the next timer reload
    sta $307
    rts

set_normal
    ldx #<IRQ_TIMER_200HZ
    lda #>IRQ_TIMER_200HZ
    bne set_timer                    ; Always: the high byte is not zero
.)



_Inc40x4
.(
    lda #40*4
    bne add
+_Inc40
    lda #40
add
    clc
    adc tmp0+0
    sta tmp0+0
    bcc skip
    inc tmp0+1
skip
    rts
.)


_UpdateVisuals
.(
    jsr _WaitIRQ

    ; IRQ ticks since the previous pass: 1, more when a pass takes longer than a tick (fast forward)
    lda _VblCounter
    tax
    sec
    sbc last_vbl
    stx last_vbl
    pha                         ; Kept for the tape counter

    ; Spools are 3 bytes wide by 16 tall = 48 bytes per frame, 4 frames
    ; Left spool is at 72,47
    ; Right spool at 120,47
    jsr _UpdateSpools
    jsr _UpdateTapeBand

    jsr _UpdateVUMeters

    ; The tape counter has four digits at 192,20, 198,20, 204,20 and 210,20
    ; Each digit is 6x7 pixels and represents a 7 segment digits in italics 
    ; Normal speed is slower than a normal second counter
    .(
    pla                         ; IRQ ticks since the previous pass
    clc
    adc digits_ticks
    sta digits_ticks
    cmp #70
    bcc skip
        sbc #70                     ; Carry set: the ticks left over count towards the next one
        sta digits_ticks

        ; Increment the tape counter value
        php
        sei
        sed
        clc
        lda digits_bcd+1
        adc #1
        sta digits_bcd+1
        lda digits_bcd+0
        adc #0
        sta digits_bcd+0
        plp                         ; Restores both the I and D original values
        ; Print the two pairs of digits
        lda digits_bcd+0
        ldy #1
        jsr PrintTapeCounterPair
        lda digits_bcd+1
        iny                         ; 3: the first pair left Y on its second digit
        jsr PrintTapeCounterPair
skip
    .)

    rts
.)


; MARK: Tape Counter
; A=two BCD digits, Y=screen column of the first one
PrintTapeCounterPair
.(
    pha
    lsr
    lsr
    lsr
    lsr
    jsr PrintTapeCounterDigit
    iny
    pla
    and #15
    ; Fall through
; A=digit (0-9), Y=screen column (1-4: the digits are grouped on the right), Y is preserved
+PrintTapeCounterDigit
    asl        ; x2
    asl        ; x4
    asl        ; x8, carry clear: the digit is at most 9
    tax
    adc #7
    sta auto_digit

    ; Start of the counter's row on screen: Y is the column
    lda #<$a000+20*40+31
    sta tmp0+0
    lda #>$a000+20*40+31
    sta tmp0+1

loop_digit
    lda _Digits,x
    sta (tmp0),y
    
    jsr _Inc40

    inx 
auto_digit = *+1    
    cpx #7
    bne loop_digit

    rts
.)


_Digits
    .byt %1001100  ; 0
    .byt %1010010
    .byt %1010010
    .byt %1000000
    .byt %1100100
    .byt %1100100
    .byt %1011000
    .byt 0

    .byt %1000000  ; 1
    .byt %1000010
    .byt %1000010
    .byt %1000000
    .byt %1000100
    .byt %1000100
    .byt %1000000
    .byt 0

    .byt %1001100  ; 2
    .byt %1000010
    .byt %1000010
    .byt %1011100
    .byt %1100000
    .byt %1100000
    .byt %1011000
    .byt 0

    .byt %1001100  ; 3
    .byt %1000010
    .byt %1000010
    .byt %1011100
    .byt %1000100
    .byt %1000100
    .byt %1011000
    .byt 0

    .byt %1000000  ; 4
    .byt %1010010
    .byt %1010010
    .byt %1011100
    .byt %1000100
    .byt %1000100
    .byt %1000000
    .byt 0

    .byt %1001100  ; 5
    .byt %1010000
    .byt %1010000
    .byt %1011100
    .byt %1000100
    .byt %1000100
    .byt %1011000
    .byt 0

    .byt %1001100  ; 6
    .byt %1010000
    .byt %1010000
    .byt %1011100
    .byt %1100100
    .byt %1100100
    .byt %1011000
    .byt 0

    .byt %1001100  ; 7
    .byt %1000010
    .byt %1000010
    .byt %1000000
    .byt %1000100
    .byt %1000100
    .byt %1000000
    .byt 0

    .byt %1001100  ; 8
    .byt %1010010
    .byt %1010010
    .byt %1011100
    .byt %1100100
    .byt %1100100
    .byt %1011000
    .byt 0

    .byt %1001100  ; 9
    .byt %1010010
    .byt %1010010
    .byt %1011100
    .byt %1000100
    .byt %1000100
    .byt %1011000
    .byt 0
    



; MARK: VU Meter
#define VU_LEFT_SCREEN      $a000+37*40+32   // Top indicator of each VU meter
#define VU_RIGHT_SCREEN     $a000+37*40+34
.asserteq (VU_LEFT_SCREEN)/256, (VU_RIGHT_SCREEN)/256, "The VU meters must be on the same page: _UpdateVUMeter only takes the low byte of their address"

_UpdateVUMeters
.(
    ; Design for the VU meter:
    ; - 20 levels, from 192,37 to 192,113 and 204,37 to 204,113
    ; - Each indicator is 6x2 and separated from the next by two black bars
    ; - Each meter shows its own channel plus half of channel C
    lda _MusicPsgvolumeA
    ldy #<(VU_LEFT_SCREEN)
    jsr _UpdateVUMeter
    lda _MusicPsgvolumeB
    ldy #<(VU_RIGHT_SCREEN)
    ; Fall-through
; A=volume of the meter's channel, Y=low byte of the meter's screen address
+_UpdateVUMeter
    sty tmp0+0
    ldy #>(VU_LEFT_SCREEN)      ; Both meters are on the same page
    sty tmp0+1

    ; Total volume: the channel plus half of channel C, kept to 0-31
    sta total_volume
    lda _MusicPsgvolumeC
    and #15
    lsr                         ; 0-7, the carry rounds it up
    adc total_volume
    and #31
    sta total_volume

    ; From the top: the dithered pattern above the volume, then the full pattern down to the bottom
    ldx #20
loop
    ldy #0
    cpx total_volume            ; Carry clear: this indicator is lit
    lda #%01111111              ; bright LED
    bcc lit_top
    lda #%01101010              ; dimmed LED (top part)
lit_top
    sta (tmp0),y
    ldy #40
    bcc lit_bottom
    lda #%01010101              ; dimmed LED (bottom part)
lit_bottom
    sta (tmp0),y

    jsr _Inc40x4
    dex
    bne loop
    rts
.)



; MARK: Spools
#define SPOOL_LEFT_SCREEN   $a000+47*40+12
#define SPOOL_RIGHT_SCREEN  $a000+47*40+20
.asserteq (SPOOL_LEFT_SCREEN)/256, (SPOOL_RIGHT_SCREEN)/256, "The spools must be on the same page: _TurnSpool only reads the low byte of their address from a table"

#define SPOOL_STEPS         34    // Entries in _SpoolSpeed: the tape moves SPOOL_STEPS-1 steps from one spool to the other
#define SPOOL_STEP_TICKS    247   // IRQ ticks per step: 33 steps must fit in the shortest side (side B: 8183 ticks), retune it when the music changes

; Each side starts with all the tape on one spool: the left one on side A, the right one on side B
_ResetSpools
    lda _VblCounter             ; The ticks are counted from now
    sta last_vbl
    lda tape_reverse
    and #SPOOL_STEPS-1
    sta right_spool_fill
    rts

; The tape passes the head at a constant speed, so a spool turns faster the less tape it holds:
; each spool reads _SpoolSpeed at the amount of tape it holds, the same way on both sides.
; A=IRQ ticks since the previous pass
_UpdateSpools
.(
    ; Every SPOOL_STEP_TICKS ticks one step of tape moves to the other spool: +1 on the right one on side A, -1 on side B
    clc
    adc step_ticks
    cmp #SPOOL_STEP_TICKS
    bcc no_step
    sbc #SPOOL_STEP_TICKS       ; Carry set: the ticks left over count towards the next step
no_step
    sta step_ticks
    bcc same_step               ; Carry clear: no step yet
    lda tape_reverse            ; Either 0 or 255 depending of the playing side
    ora #1                      ; Forces it to 1 for side A
    clc
    adc right_spool_fill
    cmp #SPOOL_STEPS            ; Out of 0-33 at either end (34, or 255 below 0): the tape stays where it is
    bcs same_step
    sta right_spool_fill
same_step

    ; Right spool
    ldx #1
    ldy right_spool_fill
    lda _SpoolSpeed,y
    jsr _TurnSpool

    ; Left spool: it holds the rest of the tape
    lda #SPOOL_STEPS-1
    sec
    sbc right_spool_fill
    tay
    ldx #0
    lda _SpoolSpeed,y
    ; Fall through
; X=spool (0=left, 1=right), A=speed: advances the spool's phase and redraws it when its frame changes
+_TurnSpool
    clc
    adc spool_phase,x
    sta spool_phase,x

    ; The sprite frame is the top two bits of the phase
    asl                         ; The 6502 does rotations over 9 bits using the carry
    rol
    rol
    eor tape_reverse            ; Side B: frame 3-frame, so both spools turn the other way
    and #3                      ; Mask out the irrelevant speed bits -> frame number in the animation image
    cmp spool_frame,x           ; Optimization: If the animation frame does not change, skip it. Mostly matters in fast forward mode where the player plays a lot faster and uses more CPU time
    beq skip_spool_update       ; Still the frame on screen
    sta spool_frame,x
    tay

    lda _SpoolScreenLow,x       ; Fetch the low byte of the spool location on screen
    sta tmp0+0
    lda #>(SPOOL_LEFT_SCREEN)   ; Both spools are on the same page
    sta tmp0+1

    lda _TapeSpoolFrameStart,y  ; Get the start offset to the proper animation phase
    tax
    clc
    adc #16*3                   ; End offset
    sta auto_spool_end

    ; Draw the frame: 16 rows of 3 bytes (X is incremented before each read, hence the -1)
loop_draw
    inx
    lda _TapeSpool-1,x
    ldy #0
    sta (tmp0),y

    inx
    lda _TapeSpool-1,x
    iny
    sta (tmp0),y

    inx
    lda _TapeSpool-1,x
    iny
    sta (tmp0),y

    jsr _Inc40
auto_spool_end = *+1
    cpx #0                      ; Offset of the frame's last byte
    bne loop_draw
skip_spool_update
    rts
.)

; Phase step per frame for the filling spool (64 = one sprite frame), from an empty hub (11mm) to a full one (24mm)
_SpoolSpeed      .byt 13,12,12,11,11,10,10,10,9,9,9,9,8,8,8,8,8,8,7,7,7,7,7,7,7,7,6,6,6,6,6,6,6,6
_SpoolScreenLow  .byt <(SPOOL_LEFT_SCREEN),<(SPOOL_RIGHT_SCREEN)     ; Low byte of the screen address for each of the rotating spools

_TapeSpoolFrameStart      ; Offset of each frame in _TapeSpool
    .byt 16*3*0           ;   0
    .byt 16*3*1           ;  48
    .byt 16*3*2           ;  96
    .byt 16*3*3           ; 144
; The spool: 4 frames of 18x16 pixels (3 bytes per row, 48 bytes per frame), bit 6 set: HIRES pixel bytes
_TapeSpool
    ; Frame 0
    .byt %1000000,%1011110,%1000000
    .byt %1000001,%1111111,%1100000
    .byt %1000111,%1100001,%1111000
    .byt %1000111,%1110011,%1111000
    .byt %1001100,%1110011,%1001100
    .byt %1001100,%1000000,%1001100
    .byt %1011000,%1000000,%1000110
    .byt %1011110,%1000000,%1011110
    .byt %1011110,%1000000,%1011110
    .byt %1011000,%1000000,%1000110
    .byt %1001100,%1000000,%1001100
    .byt %1001100,%1110011,%1001100
    .byt %1000111,%1110011,%1111000
    .byt %1000111,%1100001,%1111000
    .byt %1000001,%1111111,%1100000
    .byt %1000000,%1011110,%1000000
    ; Frame 1
    .byt %1000000,%1011110,%1000000
    .byt %1000001,%1111111,%1100000
    .byt %1000111,%1100111,%1111000
    .byt %1000111,%1000110,%1011000
    .byt %1001111,%1100100,%1001100
    .byt %1001101,%1100000,%1001100
    .byt %1011000,%1000000,%1111110
    .byt %1011000,%1000000,%1011110
    .byt %1011110,%1000000,%1000110
    .byt %1011111,%1000000,%1000110
    .byt %1001100,%1000001,%1101100
    .byt %1001100,%1001001,%1111100
    .byt %1000110,%1011000,%1111000
    .byt %1000111,%1111001,%1111000
    .byt %1000001,%1111111,%1100000
    .byt %1000000,%1011110,%1000000
    ; Frame 2
    .byt %1000000,%1011110,%1000000
    .byt %1000001,%1111111,%1100000
    .byt %1000111,%1101101,%1111000
    .byt %1000110,%1001100,%1011000
    .byt %1001110,%1000000,%1011100
    .byt %1001111,%1000000,%1111100
    .byt %1011011,%1000000,%1110110
    .byt %1011000,%1000000,%1000110
    .byt %1011000,%1000000,%1000110
    .byt %1011011,%1000000,%1110110
    .byt %1001111,%1000000,%1111100
    .byt %1001110,%1000000,%1011100
    .byt %1000110,%1001100,%1011000
    .byt %1000111,%1101101,%1111000
    .byt %1000001,%1111111,%1100000
    .byt %1000000,%1011110,%1000000
    ; Frame 3
    .byt %1000000,%1011110,%1000000
    .byt %1000001,%1111111,%1100000
    .byt %1000111,%1111001,%1111000
    .byt %1000110,%1011000,%1111000
    .byt %1001100,%1010001,%1111100
    .byt %1001100,%1000001,%1101100
    .byt %1011110,%1000000,%1000110
    .byt %1011111,%1000000,%1000110
    .byt %1011000,%1000000,%1111110
    .byt %1011000,%1000000,%1011110
    .byt %1001101,%1100000,%1001100
    .byt %1001111,%1100010,%1001100
    .byt %1000111,%1000110,%1011000
    .byt %1000111,%1100111,%1111000
    .byt %1000001,%1111111,%1100000
    .byt %1000000,%1011110,%1000000



; MARK: Tape Band
#define BAND_SCREEN         $a000+47*40+15   // Tape band between the spools...
#define BAND_WIDTH          5                // ...in bytes (30 pixels)...
#define BAND_ROWS           16               // ...and rows
#define BAND_GAP_FILL       6                // Gap pixels between the two 6 pixel edge drawings

; Through the cassette window, the gap between the two tape packs slides across the band:
; side A unwinds the left spool so the gap moves left, side B winds it back, about one pixel every 13 seconds.
; Each row is the left tape pack, the gap, then the right tape pack. The gap shows the reflective back of the cassette (white), the tape is black.
; How far each pack reaches on each row comes from _EdgeCurvatures: its curvature follows how much tape that spool holds, round when nearly empty, flat when full.
_UpdateTapeBand
.(
    ; Tape on the left spool, 0-33
    lda #SPOOL_STEPS-1
    sec
    sbc right_spool_fill
    cmp band_left_fill
    bne redraw
    rts                         ; Still the band on screen
redraw
    sta band_left_fill

    ; Gap position: amount*3/8 + amount/32 - 1 spreads 0-33 over -1 to 12 without ever stepping back,
    ; so the gap (two 6 pixel edges and the fill) goes from touching the right spool to touching the left one.
    ; What is kept is where the left edge drawing ends: position+6
    tay
    asl                         ; Carry clear: the amount is at most 33
    adc band_left_fill          ; amount*3
    lsr
    lsr
    lsr
    cpy #32                     ; Carry = amount/32
    adc #5                      ; + amount/32 - 1 + 6
    sta band_edge_end

    ; Edge curvatures: each from the amount of tape on its own spool
    lda band_left_fill
    jsr EdgeCurvatureOffset
    sta auto_left_curve
    lda #SPOOL_STEPS-1
    sec
    sbc band_left_fill
    jsr EdgeCurvatureOffset
    sta auto_right_curve

    lda #<(BAND_SCREEN)
    sta tmp0+0
    lda #>(BAND_SCREEN)
    sta tmp0+1
    ldx #0
loop_row
    ; Row of the edge drawings: rows 8-15 mirror rows 7-0
    txa
    cmp #BAND_ROWS/2
    bcc top_half
    eor #BAND_ROWS-1
top_half
    sta band_row

    ; Gap pixels: both edges plus the fill
    ldy band_row
auto_right_curve = *+1
    lda _EdgeCurvatures,y       ; Low byte patched with the right edge's curvature
    sta band_gap
auto_left_curve = *+1
    lda _EdgeCurvatures,y       ; Low byte patched with the left edge's curvature
    sta band_row                ; Gap pixels of the left edge
    clc
    adc band_gap
    adc #BAND_GAP_FILL
    sta band_gap

    ; Left tape pack pixels before the gap: the left edge's tape part
    lda band_edge_end
    sec
    sbc band_row
    bpl tape_ok
    adc band_gap                ; The gap starts under the left spool: only draw what is in the band (carry clear: the sbc borrowed)
    sta band_gap
    lda #0
tape_ok
    sta band_tape

    ldy #0
loop_byte
    lda #1                      ; Marker bit: it reaches bit 6 (the HIRES pixel byte flag) after 6 pixels
    sta band_byte
loop_pixel
    lda band_tape
    beq not_before
    dec band_tape
    clc                         ; Tape: left tape pack
    bcc store_pixel
not_before
    lda band_gap
    cmp #1                      ; Carry set while gap pixels remain: gap, then clear: right tape pack
    bcc store_pixel
    dec band_gap
store_pixel
    rol band_byte
    bit band_byte
    bvc loop_pixel              ; Less than 6 pixels so far
    lda band_byte
    sta (tmp0),y
    iny
    cpy #BAND_WIDTH
    bne loop_byte

    jsr _Inc40
    inx
    cpx #BAND_ROWS
    bne loop_row
    rts

; A=tape on a spool (0-33): returns in A the low byte of the address in _EdgeCurvatures of the edge curvature for that
; much tape, from the first one (nearly empty spool, round) to the last one, 24 bytes further (nearly full spool, almost flat)
EdgeCurvatureOffset
    cmp #32
    bcc curvature_ok
    lda #24                     ; The last curvature also covers 32 and 33
curvature_ok
    and #%11111000              ; 8 rows per curvature: amount/8*8
    clc
    adc #<_EdgeCurvatures
    rts
.)

.asserteq (_EdgeCurvatures)/256, (_EdgeCurvatures+24)/256, "EdgeCurvatureOffset only patches the low byte of _EdgeCurvatures: the curvatures must not cross a page"

; The edge of a tape pack seen through the window, 4 curvatures of 8 rows (the bottom 8 rows mirror these): 
; The value is the number of pixels from the center of the pool
_EdgeCurvatures
    ; Curvature 0: nearly empty spool, round
    .byt 4       ; %001111
    .byt 3       ; %000111
    .byt 2       ; %000011
    .byt 3       ; %000111
    .byt 2       ; %000011
    .byt 1       ; %000001
    .byt 2       ; %000011
    .byt 1       ; %000001
    ; Curvature 1: about a third full
    .byt 3       ; %000111
    .byt 2       ; %000011
    .byt 2       ; %000011
    .byt 2       ; %000011
    .byt 2       ; %000011
    .byt 1       ; %000001
    .byt 2       ; %000011
    .byt 1       ; %000001
    ; Curvature 2: about two thirds full
    .byt 3       ; %000111
    .byt 2       ; %000011
    .byt 2       ; %000011
    .byt 2       ; %000011
    .byt 1       ; %000001
    .byt 1       ; %000001
    .byt 1       ; %000001
    .byt 1       ; %000001
    ; Curvature 3: nearly full spool, almost flat
    .byt 2       ; %000011
    .byt 1       ; %000001
    .byt 2       ; %000011
    .byt 1       ; %000001
    .byt 1       ; %000001
    .byt 1       ; %000001
    .byt 1       ; %000001
    .byt 1       ; %000001



; MARK: Arrows
#define ARROW_LEFT_SCREEN   $a000+22*40+12   // Top left of each direction arrow
#define ARROW_RIGHT_SCREEN  $a000+22*40+21
.asserteq (ARROW_LEFT_SCREEN)/256, (ARROW_RIGHT_SCREEN)/256, "The direction arrows must be on the same page: _XorLeftArrow only sets the low byte of their address"

; Both arrows switch on and off twice, 50 frames each: the calls and fall-throughs run blink_once four times
_BlinkArrows
.(
    jsr blink_twice
blink_twice
    jsr blink_once
blink_once
    jsr _XorLeftArrow
    jsr _XorRightArrow
    lda #50
    sta _param0+0
    lda #0
    sta _param0+1
    jmp _WaitFramesAsm
.)

; Each call flips the arrow on screen: the first one highlights it, the second one switches it off
_XorLeftArrow
.(
    ldy #<(ARROW_LEFT_SCREEN)
    ldx #(2*7)*0                ; Offset of the arrow in _TapeDirection
    beq xor_arrow               ; Always: X is zero
    ; Right arrow
+_XorRightArrow
    ldy #<(ARROW_RIGHT_SCREEN)
    ldx #(2*7)*1
xor_arrow
    sty tmp0+0
    ldy #>(ARROW_LEFT_SCREEN)   ; Both arrows are on the same page
    sty tmp0+1
    txa
    clc
    adc #2*7
    sta auto_direction_end
loop
    ldy #0
    lda (tmp0),y
    eor _TapeDirection,x        ; The arrow data has no bit 6, so the screen byte keeps its pixel flag
    sta (tmp0),y
    inx
    iny

    lda (tmp0),y
    eor _TapeDirection,x
    sta (tmp0),y

    jsr _Inc40

    inx
auto_direction_end = *+1
    cpx #0                      ; End of the arrow's data
    bne loop
    rts
.)    

; Each arrow is 12x7 pixels
_TapeDirection
    ; Left arrow (located at 72,22 on the image)
    .byt %000000,%001000
    .byt %000000,%101000
    .byt %000010,%101000
    .byt %000010,%101000
    .byt %000010,%101000
    .byt %000000,%101000
    .byt %000000,%001000
    ; Right arrow (located at 126,22 on the image)
    .byt %001000,%000000
    .byt %001010,%000000
    .byt %001010,%100000
    .byt %001010,%100000
    .byt %001010,%100000
    .byt %001010,%000000
    .byt %001000,%000000



EndData

	.bss

* = _Mixtape+1280      ; Must match EXPORT_ADDRESS for the medley in osdk_makedata.bat (0xc500)

; -------------------------------------------------------------------------------
; The space between here and _LoaderResidentStart is temporary and will be
; overwritten by module overlay data. This is expected and by design.
; _LoaderResidentStart must be above the highest module overlay address (~$FA90).
; Adjust LOADER_RESIDENT_START if the resident code outgrows the $FFDE limit.
; -------------------------------------------------------------------------------
.assert * >= EndData, "_MusicTrackBuffer location overwrites the Mixtape buffer"
#if DISPLAYINFO=1
#print - Remaining Mixtape room before music track buffer = (* - EndData)
#endif

#if DISPLAYINFO=1
#print - Music Side A size = (LOADER_MUSIC_MEDLEY_A_SIZE)
#print - Music Side B size = (LOADER_MUSIC_MEDLEY_B_SIZE)
#endif

#if LOADER_MUSIC_MEDLEY_A_SIZE > LOADER_MUSIC_MEDLEY_B_SIZE
_MusicTrackBuffer      .dsb LOADER_MUSIC_MEDLEY_A_SIZE
#else
_MusicTrackBuffer      .dsb LOADER_MUSIC_MEDLEY_B_SIZE
#endif
_MusicTrackBufferEnd

#if DISPLAYINFO=1
#print - Remaining space before loader = (FLOPPY_LOADER_RESIDENT_ADDRESS - *)
#endif
.assert * <= FLOPPY_LOADER_RESIDENT_ADDRESS, "Mixtape data exceeds loader resident area"
