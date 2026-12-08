
#include "params.h"
#include "game_enums.h"

    .zero

_gInputMessage      .dsb 2      ; Contains the message prompt shown to the user
_gAskQuestion       .dsb 1      ; Should the prompt ("what do you want to do now?", "in what?") be shown
_gInputBufferPos    .dsb 1      ; Position in the edit buffer
_gInputMaxSize      .dsb 1      ; Maximum number of characters accepted 
_gWordCount         .dsb 1      ; How many tokens/word did we find in the input buffer
_gAnswerProcessingCallback .dsb 2
_gInputShift        .dsb 1
_gInputErrorCounter .dsb 1
_gInputErrorHint    .dsb 1      ; Not zero when the error is in the action being typed: "Try HELP" shows instead of the item highlights
_gInputDone         .dsb 1
_gWordBuffer        .dsb MAX_WORDS 	; One byte identifier of each of the identified words (verb, then items) @enum word_id|item_id

    .text

_gInputAcceptsEmpty     .byt 0
_gContainerRequestMode  .byt 0   ; Set to 1 during "Carry in what?" prompts

// MARK:Reset Input
_ResetInput
.(
    lda #1
    sta _gAskQuestion

    lda #0
    sta _gInputBufferPos
    sta _gInputBuffer+0
    sta _gInputErrorCounter
    sta _gInputKey
    sta _gInputShift
    sta _gInputDone
    sta _gWordCount

    jmp _WaitReleasedKey            ; Remove any key in the buffer and wait for the keys to not be pressed anymoe
.)


#ifdef MODULE_GAME
// MARK:Input Check Key
_InputCheckKey
.(
    ldx _gInputErrorCounter
    beq skip_counter
    dec _gInputErrorCounter
skip_counter    

    jsr _ReadKeyNoBounce    ; Result in X
    stx _gInputKey
    beq InputQuit

    ldx #0
    lda _KeyBank+4          ; Left shift
    ora _KeyBank+7          ; Right shift 
    and #16                 ; The two shift keys are on the same column
    beq save_shift
    inx                     ; Shifted!
save_shift    
    stx _gInputShift

+InputQuit                  ; WARNING: Used by multiple commands
    rts
.)


// MARK:Input Delete Character
_InputDeleteCharacter
.(
    ldx _gInputBufferPos
    beq empty
    dex
    stx _gInputBufferPos
    lda #0
    sta _gInputBuffer,x
empty
    rts
.)    


// MARK:Input Delete
_InputDelete
.(    
    ldx _gInputBufferPos
    beq InputQuit               ; Nothing to delete, the buffer is already empty

    lda _KeyBank+2              ; Check if CTRL is pressed
    and #16
    bne delete_word

delete_character                ; Delete a single character
    jsr _InputDeleteCharacter

    ldx #<_KeyClickHData        ; Play a key click sound
    ldy #>_KeyClickHData
    jmp _PlaySoundAsmXY

delete_word                     ; Delete the current word
    jsr _InputDeleteCharacter   ; Returns the new position in X
    txa
    beq done_deleting_word      ; Buffer empty
    lda _gInputBuffer-1,x
    cmp #32
    bne delete_word             ; We keep space separators

done_deleting_word
    ldx #<_Swoosh               ; Play a "swoosh" sound
    ldy #>_Swoosh
    jsr _PlaySoundAsmXY

    lda #1
    sta _gAskQuestion
    rts
.)


// MARK:Input Default Key
_InputDefaultKey
.(
    jsr _ValidateInputSpace
    beq _InputError
    
    lda _gInputKey
    cmp #32                     ; Is it a displayable character?
    bcc InputQuit

    ldx _gInputShift
    bne not_shifted_letter      ; If shift is pressed, we skip the lowercase-ization
    cmp #"A"
    bcc not_shifted_letter
    cmp #"Z"+1
    bcs not_shifted_letter
letter_a_z
    ora #32
    sta _gInputKey              ; Ensure the character is lower case
not_shifted_letter

    ldx _gInputBufferPos
    cpx _gInputMaxSize          ; Do we still have room in the buffer?
    bcs _InputError
    
    ldx _gInputBufferPos
    sta _gInputBuffer,x         ; Insert the new character in the input buffer
    inx
    lda #0
    sta _gInputBuffer,x         ; And put the null terminator
    stx _gInputBufferPos

    jsr _ParseInputBuffer       ; Call the parser to figure out if the word is valid or not by setting the color
    lda _gInputWordColor
    cmp #e_INPUT_WORD_INVALID   ; No keyword starts like this
    beq refuse_character

clickSound    
    ldx #<_KeyClickLData
    ldy #>_KeyClickLData
    jmp _PlaySoundAsmXY

refuse_character
    jsr _InputDeleteCharacter

+_InputError
    lda #25
    sta _gInputErrorCounter

    ; "Try HELP" when the error is in the action (the first word), except RETURN after a valid action: then an item is missing
    ldx #0
    lda _gContainerRequestMode      ; Answering "Carry it in what?": the first word is an item
    bne set_hint
    lda _gInputWordStart            ; Not the first word
    bne set_hint
    lda _gInputKey
    cmp #KEY_RETURN
    bne show_hint
    lda _gWordBuffer+0
    cmp #e_WORD_COUNT_
    bne set_hint                    ; RETURN after a valid action
show_hint
    dex
set_hint
    stx _gInputErrorHint

+_PlayErrorSound
    ldx #<_ErrorPlop
    ldy #>_ErrorPlop
    jmp _PlaySoundAsmXY
.)
#endif



_EndInputUtils_
