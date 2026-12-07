;=====================================================================
; MARIO.ASM - SUPER MARIO ENGINE  (v2: sound + new faces + faster)
; EL2003 Computer Organization and Assembly Language - Semester Project
;
; 16-bit side-scrolling platformer, DOSBox, x86 NASM, VGA Mode 13h.
; Build : nasm -f bin mario.asm -o MARIO.COM
; Run   : MARIO   (DOSBox)   -  M key toggles sound on/off
;
; CHANGES IN THIS VERSION
;  1. SOUND   : PC speaker (PIT channel 2). Jump, coin, stomp, kick, bump,
;               brick break, mushroom, power-down, 1-UP, death, flag pole +
;               fanfare, game over, menu blips, pause. Notes are tables of
;               (divisor, frames) played by UpdateSound once per frame.
;  2. FACES   : Mario (cap, eye, nose, moustache), Super Mario head, angry
;               Goomba (brows + fangs), Koopa (snout, eye, mouth), smiling
;               Mushroom with eyes: every character looks different.
;  3. SPEED   : * 32-bit block moves (REP MOVSD / STOSD) for frame buffer
;               copy, clear and tiles (cpu 386; DOSBox is always 386+)
;             * 8x8 text at scale 1 is drawn directly (it used one FillRect
;               call per lit pixel = thousands of calls per frame)
;             * DrawMap reads the map directly instead of GetTile per tile
;             * retrace wait removed from BufferToScreen (no frame stall)
;  TIP: in DOSBox use  cycles=max  (or Ctrl+F12) for full speed.
;=====================================================================
        cpu     386                     ; 32-bit block moves (still 16-bit code)
        bits    16
        org     100h

        jmp     Main

; ===================== constants =====================
VIDEO_SEG       equ     0A000h
SCREEN_W        equ     320
SCREEN_H        equ     200
BUF_PARAS       equ     0FA0h
BUF_WORDS       equ     32000
BUF_DWORDS      equ     16000
TILE_SIZE       equ     16
HUD_HEIGHT      equ     16
PLAY_HEIGHT     equ     192

MAP_COLS        equ     60
MAP_ROWS        equ     12
MAP_BYTES       equ     MAP_COLS*MAP_ROWS
LEVEL_PIXELS    equ     MAP_COLS*TILE_SIZE
MAX_CAMERA      equ     LEVEL_PIXELS-SCREEN_W
FOLLOW_X        equ     160
HERO_MAX_X      equ     LEVEL_PIXELS-TILE_SIZE
HERO_START_X    equ     32
HERO_START_Y    equ     160
POLE_BASE_Y     equ     144
GROUND_Y        equ     160

TILE_SKY        equ     0
TILE_GROUND     equ     1
TILE_BRICK      equ     2
TILE_QCOIN      equ     3
TILE_QMUSH      equ     4
TILE_EMPTY      equ     5
TILE_PIPE_TL    equ     6
TILE_PIPE_TR    equ     7
TILE_PIPE_BL    equ     8
TILE_PIPE_BR    equ     9
TILE_STAIR      equ     10
TILE_COIN       equ     11
TILE_POLE       equ     12
TILE_FIRST_SOLID equ    1
TILE_LAST_SOLID equ     10

HB_LEFT         equ     2
HB_RIGHT        equ     13
HB_WIDTH        equ     12
HB_CENTRE       equ     8

WALK_ACCEL      equ     0020h
BRAKE_ACCEL     equ     0040h
FRICTION        equ     0010h
MAX_WALK        equ     0180h
MAX_RUN         equ     0280h
GRAVITY         equ     0040h
JUMP_VEL        equ     0FA80h
JUMP_CUTOFF     equ     0FE00h
MAX_FALL        equ     0400h
STOMP_BOUNCE    equ     0FD00h
DEATH_VEL       equ     0FB00h
GOOMBA_SPEED    equ     0080h
KOOPA_SPEED     equ     00C0h
SHELL_SPEED     equ     0300h
MUSH_SPEED      equ     0100h

FRAME_RATE      equ     30
TIMER_RELOAD    equ     39772
INVULN_FRAMES   equ     60
FLAT_FRAMES     equ     30
KICK_GRACE      equ     8
DYING_FRAMES    equ     50
LIFELOST_FRAMES equ     60
WIN_WALK_FRAMES equ     30
START_TIME      equ     300

START_LIVES     equ     3
MAX_LIVES       equ     99
COINS_FOR_LIFE  equ     100
SCORE_MAX_HI    equ     000Fh
SCORE_MAX_LO    equ     423Fh
SHELL_KILL_PTS  equ     500
KICK_PTS        equ     400
MUSH_PTS        equ     1000
COIN_PTS        equ     200
BRICK_PTS       equ     50
TIME_BONUS_PTS  equ     50

E_TYPE          equ     0
E_STATE         equ     1
E_X             equ     2
E_XF            equ     4
E_DIR           equ     5
E_Y             equ     6
E_YF            equ     8
E_TIMER         equ     9
E_VY            equ     10
ENT_SIZE        equ     16
ENT_COUNT       equ     10

T_NONE          equ     0
T_GOOMBA        equ     1
T_KOOPA         equ     2
T_MUSH          equ     3

S_WAIT          equ     0
S_WALK          equ     1
S_FLAT          equ     2
S_SHELL         equ     3
S_SLIDE         equ     4

ST_TITLE        equ     0
ST_PLAYING      equ     1
ST_PAUSED       equ     2
ST_DYING        equ     3
ST_LIFELOST     equ     4
ST_WIN          equ     5
ST_COMPLETE     equ     6
ST_GAMEOVER     equ     7
ST_EXIT         equ     8

DEATH_HOP       equ     0
DEATH_PIT       equ     1

SC_ESC          equ     01h
SC_P            equ     19h
SC_M            equ     32h             ; sound on/off
SC_ENTER        equ     1Ch
SC_LSHIFT       equ     2Ah
SC_SPACE        equ     39h
SC_UP           equ     48h
SC_DOWN         equ     50h
SC_LEFT         equ     4Bh
SC_RIGHT        equ     4Dh
SC_F1           equ     3Bh
SC_F2           equ     3Ch
SC_F3           equ     3Dh
SC_F4           equ     3Eh

COL_BLACK       equ     0
COL_SKY         equ     32
COL_WHITE       equ     15
COL_YELLOW      equ     14
COL_RED         equ     12
COL_GRAY        equ     24
COL_GREEN       equ     10
COL_HUD_TEXT    equ     15

POLE_COL        equ     56
POLE_X          equ     POLE_COL*TILE_SIZE
FLAG_START_Y    equ     36
FLAG_END_Y      equ     128
SLIDE_SPEED     equ     3

; SND addr : start a sound sequence (keeps AX)
%macro SND 1
        push    ax
        mov     ax,%1
        call    PlaySeq
        pop     ax
%endmacro

; ===================== video =====================
SetVideoMode:
        push    bp
        mov     bp,sp
        pusha
        mov     ax,[bp+4]
        xor     ah,ah
        int     10h
        popa
        pop     bp
        ret     2

SetPalette:
        pusha
        mov     si,palette_table
.next:
        xor     bh,bh
        mov     bl,[si]
        cmp     bl,0FFh
        je      .done
        mov     dh,[si+1]
        mov     ch,[si+2]
        mov     cl,[si+3]
        mov     ax,1010h
        int     10h
        add     si,4
        jmp     .next
.done:
        popa
        ret

PutPixel:
        push    bp
        mov     bp,sp
        pusha
        push    es
        mov     ax,[bp+6]
        cmp     ax,SCREEN_H
        jae     .done
        mov     bx,[bp+8]
        cmp     bx,SCREEN_W
        jae     .done
        mov     di,ax
        shl     di,8
        shl     ax,6
        add     di,ax
        add     di,bx
        mov     es,[bufseg]
        mov     al,[bp+4]
        mov     [es:di],al
.done:
        pop     es
        popa
        pop     bp
        ret     6

; FillRect x, y, w, h, colour (clipped)
FillRect:
        push    bp
        mov     bp,sp
        pusha
        push    es
        mov     es,[bufseg]
        mov     ax,[bp+12]
        mov     bx,ax
        add     bx,[bp+8]
        cmp     ax,0
        jge     .xLowOk
        xor     ax,ax
.xLowOk:
        cmp     bx,SCREEN_W
        jle     .xHighOk
        mov     bx,SCREEN_W
.xHighOk:
        cmp     ax,bx
        jge     .done
        mov     dx,[bp+10]
        mov     si,dx
        add     si,[bp+6]
        cmp     dx,0
        jge     .yLowOk
        xor     dx,dx
.yLowOk:
        cmp     si,SCREEN_H
        jle     .yHighOk
        mov     si,SCREEN_H
.yHighOk:
        cmp     dx,si
        jge     .done
        sub     bx,ax
        sub     si,dx
        mov     di,dx
        shl     di,8
        shl     dx,6
        add     di,dx
        add     di,ax
        mov     al,[bp+4]
        cld
.row:
        mov     cx,bx
        push    di
        rep     stosb
        pop     di
        add     di,SCREEN_W
        dec     si
        jnz     .row
.done:
        pop     es
        popa
        pop     bp
        ret     10

; BufferClear colour : REP STOSD (4 pixels per iteration)
BufferClear:
        push    bp
        mov     bp,sp
        pusha
        push    es
        mov     es,[bufseg]
        xor     di,di
        mov     al,[bp+4]
        mov     ah,al
        mov     bx,ax
        shl     eax,16
        mov     ax,bx                   ; EAX = colour in all 4 bytes
        mov     cx,BUF_DWORDS
        cld
        rep     stosd
        pop     es
        popa
        pop     bp
        ret     2

; BufferToScreen : one REP MOVSD of 64000 bytes (no retrace stall)
BufferToScreen:
        pusha
        push    ds
        push    es
        mov     ax,[bufseg]
        mov     ds,ax
        mov     ax,VIDEO_SEG
        mov     es,ax
        xor     si,si
        xor     di,di
        mov     cx,BUF_DWORDS
        cld
        rep     movsd
        pop     es
        pop     ds
        popa
        ret

; DrawSprite x, y, bitmap, flags(bit0 = mirror); colour 0 transparent
DrawSprite:
        push    bp
        mov     bp,sp
        pusha
        push    es
        mov     es,[bufseg]
        mov     dx,[bp+8]
        mov     cx,16
.rowLoop:
        push    cx
        cmp     dx,SCREEN_H
        jae     .skipRow
        mov     di,dx
        shl     di,8
        mov     bx,dx
        shl     bx,6
        add     di,bx
        mov     si,16
        sub     si,cx
        shl     si,4
        add     si,[bp+6]
        mov     bx,[bp+10]
        cld
        test    word [bp+4],1
        jz      .pixels
        add     si,15
        std
.pixels:
        mov     cx,16
.pixLoop:
        lodsb
        test    al,al
        jz      .nextPix
        cmp     bx,SCREEN_W
        jae     .nextPix
        mov     [es:di+bx],al
.nextPix:
        inc     bx
        loop    .pixLoop
        cld
.skipRow:
        pop     cx
        inc     dx
        loop    .rowLoop
        pop     es
        popa
        pop     bp
        ret     8

; DrawTileFast x, y, bitmap : 4 x MOVSD per row
DrawTileFast:
        push    bp
        mov     bp,sp
        pusha
        push    es
        mov     es,[bufseg]
        mov     di,[bp+6]
        mov     ax,di
        shl     di,8
        shl     ax,6
        add     di,ax
        add     di,[bp+8]
        mov     si,[bp+4]
        mov     dx,16
        cld
.row:
        mov     cx,4
        rep     movsd
        add     di,SCREEN_W-16
        dec     dx
        jnz     .row
        pop     es
        popa
        pop     bp
        ret     6

DrawTile:
        push    bp
        mov     bp,sp
        pusha
        mov     bx,[bp+4]
        test    bx,bx
        jz      .done
        shl     bx,1
        mov     si,[tile_art+bx]
        mov     ax,[bp+8]
        cmp     word [bp+4],TILE_COIN
        jae     .clipped
        cmp     ax,0
        jl      .clipped
        cmp     ax,SCREEN_W-TILE_SIZE
        jg      .clipped
        push    ax
        push    word [bp+6]
        push    si
        call    DrawTileFast
        jmp     short .done
.clipped:
        push    ax
        push    word [bp+6]
        push    si
        push    word 0
        call    DrawSprite
.done:
        popa
        pop     bp
        ret     6

InitFont:
        pusha
        push    es
        push    bp
        mov     ax,1130h
        mov     bh,03h
        int     10h
        mov     [font_off],bp
        mov     ax,es
        mov     [font_seg],ax
        pop     bp
        pop     es
        popa
        ret

; DrawGlyph x, y, seg, off, colour, scale
; scale 1 = direct pixel writes (fast path used by the HUD)
DrawGlyph:
        push    bp
        mov     bp,sp
        pusha
        push    es
        cmp     word [bp+4],1
        jne     .general
        cld
        cmp     word [bp+14],SCREEN_W-8
        ja      .out
        push    ds
        mov     es,[cs:bufseg]
        mov     ds,[bp+10]
        mov     si,[bp+8]
        mov     dx,[bp+12]
        mov     cx,8
        mov     ah,[bp+6]
.frow:
        lodsb
        cmp     dx,SCREEN_H
        jae     .fnext
        mov     di,dx
        shl     di,8
        mov     bx,dx
        shl     bx,6
        add     di,bx
        add     di,[bp+14]
        mov     bh,8
.fpix:
        shl     al,1
        jnc     .fskip
        mov     [es:di],ah
.fskip:
        inc     di
        dec     bh
        jnz     .fpix
.fnext:
        inc     dx
        dec     cx
        jnz     .frow
        pop     ds
        jmp     short .out
.general:
        mov     es,[bp+10]
        mov     si,[bp+8]
        mov     dx,[bp+12]
        mov     di,8
.rowLoop:
        mov     al,[es:si]
        inc     si
        mov     bx,[bp+14]
        mov     cx,8
.bitLoop:
        test    al,80h
        jz      .dark
        push    bx
        push    dx
        push    word [bp+4]
        push    word [bp+4]
        push    word [bp+6]
        call    FillRect
.dark:
        shl     al,1
        add     bx,[bp+4]
        loop    .bitLoop
        add     dx,[bp+4]
        dec     di
        jnz     .rowLoop
.out:
        pop     es
        popa
        pop     bp
        ret     12

DrawChar:
        push    bp
        mov     bp,sp
        pusha
        mov     ax,[bp+8]
        and     ax,7Fh
        shl     ax,3
        add     ax,[font_off]
        push    word [bp+12]
        push    word [bp+10]
        push    word [font_seg]
        push    ax
        push    word [bp+6]
        push    word [bp+4]
        call    DrawGlyph
        popa
        pop     bp
        ret     10

DrawText:
        push    bp
        mov     bp,sp
        pusha
        mov     si,[bp+8]
        mov     bx,[bp+12]
.next:
        lodsb
        test    al,al
        jz      .done
        xor     ah,ah
        push    bx
        push    word [bp+10]
        push    ax
        push    word [bp+6]
        push    word [bp+4]
        call    DrawChar
        mov     ax,[bp+4]
        shl     ax,3
        add     bx,ax
        jmp     .next
.done:
        popa
        pop     bp
        ret     10

DrawTextCentered:
        push    bp
        mov     bp,sp
        pusha
        mov     si,[bp+8]
        xor     cx,cx
.count:
        cmp     byte [si],0
        je      .counted
        inc     si
        inc     cx
        jmp     .count
.counted:
        mov     ax,cx
        shl     ax,3
        mul     word [bp+4]
        mov     bx,SCREEN_W
        sub     bx,ax
        shr     bx,1
        push    bx
        push    word [bp+10]
        push    word [bp+8]
        push    word [bp+6]
        push    word [bp+4]
        call    DrawText
        popa
        pop     bp
        ret     8

; DrawNumber x, y, lo, hi, digits, colour
DrawNumber:
        push    bp
        mov     bp,sp
        pusha
        mov     si,[bp+8]
        mov     di,[bp+10]
        mov     cx,[bp+6]
        mov     bx,10
.divide:
        mov     ax,si
        xor     dx,dx
        div     bx
        mov     si,ax
        mov     ax,di
        div     bx
        mov     di,ax
        push    dx
        loop    .divide
        mov     cx,[bp+6]
        mov     bx,[bp+14]
.show:
        pop     ax
        add     ax,'0'
        push    bx
        push    word [bp+12]
        push    ax
        push    word [bp+4]
        push    word 1
        call    DrawChar
        add     bx,8
        loop    .show
        popa
        pop     bp
        ret     12

ArtInit:
        pusha
        mov     si,art_legend
.legend:
        mov     al,[si]
        test    al,al
        jz      .translate
        xor     ah,ah
        mov     bx,ax
        mov     al,[si+1]
        mov     [art_palette+bx],al
        add     si,2
        jmp     .legend
.translate:
        mov     bx,art_palette
        mov     si,art_begin
        mov     cx,art_end-art_begin
.byte:
        mov     al,[si]
        xlatb
        mov     [si],al
        inc     si
        loop    .byte
        popa
        ret

; ===================== level =====================
GetTile:
        push    bp
        mov     bp,sp
        push    bx
        push    cx
        mov     bx,[bp+6]
        mov     ax,[bp+4]
        cmp     ax,PLAY_HEIGHT
        jae     .sky
        cmp     bx,LEVEL_PIXELS
        jae     .wall
        shr     bx,4
        shr     ax,4
        mov     cx,ax
        shl     ax,6
        shl     cx,2
        sub     ax,cx
        add     bx,ax
        mov     al,[level_work+bx]
        xor     ah,ah
        jmp     short .done
.sky:
        xor     ax,ax
        jmp     short .done
.wall:
        mov     ax,TILE_GROUND
.done:
        pop     cx
        pop     bx
        pop     bp
        ret     4

IsSolid:
        push    bp
        mov     bp,sp
        push    word [bp+6]
        push    word [bp+4]
        call    GetTile
        cmp     ax,TILE_FIRST_SOLID
        jb      .no
        cmp     ax,TILE_LAST_SOLID
        ja      .no
        mov     ax,1
        jmp     short .done
.no:
        xor     ax,ax
.done:
        pop     bp
        ret     4

SetTile:
        push    bp
        mov     bp,sp
        pusha
        mov     ax,[bp+6]
        mov     cx,ax
        shl     ax,6
        shl     cx,2
        sub     ax,cx
        add     ax,[bp+8]
        mov     bx,ax
        mov     al,[bp+4]
        mov     [level_work+bx],al
        popa
        pop     bp
        ret     6

ResetMap:
        pusha
        mov     si,level_orig
        mov     di,level_work
        mov     cx,MAP_BYTES
        cld
        rep     movsb
        popa
        ret

; DrawMap : walks the map bytes directly (no GetTile call per tile)
DrawMap:
        pusha
        xor     si,si                   ; visible column counter 0..20
.column:
        mov     di,[camera_x]
        shr     di,4
        add     di,si                   ; DI = map column
        cmp     di,MAP_COLS
        jae     .nextColumn
        mov     dx,di
        shl     dx,4
        sub     dx,[camera_x]           ; DX = screen x
        lea     bx,[level_work+MAP_COLS+di] ; BX -> tile in row 1
        mov     cx,1                    ; CX = row
.row:
        mov     al,[bx]
        xor     ah,ah
        test    ax,ax
        jz      .nextRow
        push    dx
        mov     di,cx
        shl     di,4
        push    di                      ; screen y
        push    ax                      ; tile code
        call    DrawTile
.nextRow:
        add     bx,MAP_COLS
        inc     cx
        cmp     cx,MAP_ROWS
        jb      .row
.nextColumn:
        inc     si
        cmp     si,21
        jb      .column
        popa
        ret

; ===================== interrupts =====================
KeyboardISR:
        push    ax
        push    bx
        push    ds
        push    cs
        pop     ds
        in      al,60h
        cmp     al,0E0h
        je      .acknowledge
        cmp     al,0E1h
        je      .acknowledge
        mov     bl,al
        and     bl,7Fh
        xor     bh,bh
        test    al,80h
        jnz     .release
        cmp     byte [keys+bx],0
        jne     .held
        mov     byte [keys_new+bx],1
.held:
        mov     byte [keys+bx],1
        jmp     short .acknowledge
.release:
        mov     byte [keys+bx],0
.acknowledge:
        in      al,61h
        mov     ah,al
        or      al,80h
        out     61h,al
        mov     al,ah
        out     61h,al
        mov     al,20h
        out     20h,al
        pop     ds
        pop     bx
        pop     ax
        iret

TimerISR:
        push    ax
        push    ds
        push    cs
        pop     ds
        inc     word [tick_count]
        add     word [tick_acc],TIMER_RELOAD
        jc      .chain
        mov     al,20h
        out     20h,al
        pop     ds
        pop     ax
        iret
.chain:
        pop     ds
        pop     ax
        jmp     far [cs:old_tmr]

InstallInterrupts:
        pusha
        push    es
        mov     ax,3509h
        int     21h
        mov     [old_kbd],bx
        mov     [old_kbd+2],es
        mov     ax,3508h
        int     21h
        mov     [old_tmr],bx
        mov     [old_tmr+2],es
        mov     dx,KeyboardISR
        mov     ax,2509h
        int     21h
        mov     dx,TimerISR
        mov     ax,2508h
        int     21h
        cli
        mov     al,36h
        out     43h,al
        mov     ax,TIMER_RELOAD
        out     40h,al
        mov     al,ah
        out     40h,al
        sti
        pop     es
        popa
        ret

RestoreInterrupts:
        pusha
        push    ds
        cli
        mov     al,36h
        out     43h,al
        xor     al,al
        out     40h,al
        out     40h,al
        sti
        lds     dx,[old_tmr]
        mov     ax,2508h
        int     21h
        pop     ds
        push    ds
        lds     dx,[old_kbd]
        mov     ax,2509h
        int     21h
        pop     ds
        popa
        ret

WasPressed:
        push    bp
        mov     bp,sp
        push    bx
        mov     bx,[bp+4]
        xor     ah,ah
        mov     al,[keys_ev+bx]
        pop     bx
        pop     bp
        ret     2

SnapshotKeys:
        pusha
        cld
        cli
        mov     si,keys_new
        mov     di,keys_ev
        mov     cx,128
        rep     movsb
        mov     di,keys_new
        mov     cx,128
        xor     al,al
        rep     stosb
        sti
        popa
        ret

; ===================== sound =====================
; PC speaker: PIT channel 2 (port 42h) gated through port 61h bits 0-1.
; A sound is a table of word pairs (divisor, frames); divisor 0 = rest,
; frames 0 = end.  divisor = 1193182 / frequency.

; SpeakerOn : AX = divisor
SpeakerOn:
        push    ax
        mov     al,0B6h                 ; channel 2, square wave, 16-bit
        out     43h,al
        pop     ax
        out     42h,al
        mov     al,ah
        out     42h,al
        in      al,61h
        or      al,3
        out     61h,al
        ret

SpeakerOff:
        push    ax
        in      al,61h
        and     al,0FCh
        out     61h,al
        pop     ax
        ret

; PlaySeq : AX = address of a note table (ignored while muted)
PlaySeq:
        cmp     byte [snd_on],0
        je      .done
        mov     [snd_ptr],ax
        mov     word [snd_left],0
.done:
        ret

; UpdateSound : called once per frame from MainLoop
UpdateSound:
        pusha
        mov     bx,[snd_ptr]
        test    bx,bx
        jz      .done
        cmp     word [snd_left],0
        jne     .tick
.load:
        mov     bx,[snd_ptr]
        mov     ax,[bx+2]               ; frames
        test    ax,ax
        jz      .stop
        mov     [snd_left],ax
        mov     ax,[bx]                 ; divisor
        add     word [snd_ptr],4
        test    ax,ax
        jz      .rest
        call    SpeakerOn
        jmp     short .done
.rest:
        call    SpeakerOff
        jmp     short .done
.tick:
        dec     word [snd_left]
        jnz     .done
        jmp     short .load
.stop:
        mov     word [snd_ptr],0
        call    SpeakerOff
.done:
        popa
        ret

; ===================== hero =====================
AddFixed:
        push    bp
        mov     bp,sp
        push    ax
        push    bx
        mov     ax,[bp+4]
        mov     bx,[bp+6]
        add     [bx],al
        mov     al,ah
        cbw
        mov     bx,[bp+8]
        adc     [bx],ax
        pop     bx
        pop     ax
        pop     bp
        ret     6

RectOverlap:
        push    bp
        mov     bp,sp
        mov     ax,[bp+10]
        add     ax,[bp+6]
        cmp     [bp+18],ax
        jge     .no
        mov     ax,[bp+18]
        add     ax,[bp+14]
        cmp     [bp+10],ax
        jge     .no
        mov     ax,[bp+8]
        add     ax,[bp+4]
        cmp     [bp+16],ax
        jge     .no
        mov     ax,[bp+16]
        add     ax,[bp+12]
        cmp     [bp+8],ax
        jge     .no
        mov     ax,1
        jmp     short .done
.no:
        xor     ax,ax
.done:
        pop     bp
        ret     16

HeroHeight:
        mov     al,[mario_form]
        xor     ah,ah
        shl     ax,4
        add     ax,TILE_SIZE
        ret

SolidInColumn:
        push    bp
        mov     bp,sp
        push    bx
        mov     bx,[bp+4]
        push    word [bp+8]
        mov     ax,[bp+6]
        dec     ax
        push    ax
        call    IsSolid
        test    ax,ax
        jnz     .done
        push    word [bp+8]
        mov     ax,[bp+6]
        sub     ax,bx
        push    ax
        call    IsSolid
        test    ax,ax
        jnz     .done
        cmp     bx,2*TILE_SIZE
        jb      .done
        push    word [bp+8]
        mov     ax,[bp+6]
        sub     ax,TILE_SIZE
        push    ax
        call    IsSolid
.done:
        pop     bx
        pop     bp
        ret     6

HeroSteer:
        pusha
        mov     bx,MAX_WALK
        cmp     byte [keys+SC_LSHIFT],0
        je      .limitKnown
        mov     bx,MAX_RUN
.limitKnown:
        mov     al,[keys+SC_RIGHT]
        mov     ah,[keys+SC_LEFT]
        cmp     al,ah
        je      .friction
        test    al,al
        jnz     .right
        mov     byte [mario_face],1
        mov     ax,[mario_vx]
        test    ax,ax
        jle     .leftAccel
        sub     ax,BRAKE_ACCEL
        jmp     short .store
.leftAccel:
        sub     ax,WALK_ACCEL
        mov     dx,bx
        neg     dx
        cmp     ax,dx
        jge     .store
        mov     ax,dx
        jmp     short .store
.right:
        mov     byte [mario_face],0
        mov     ax,[mario_vx]
        test    ax,ax
        jge     .rightAccel
        add     ax,BRAKE_ACCEL
        jmp     short .store
.rightAccel:
        add     ax,WALK_ACCEL
        cmp     ax,bx
        jle     .store
        mov     ax,bx
        jmp     short .store
.friction:
        mov     ax,[mario_vx]
        test    ax,ax
        jz      .store
        jg      .slowPositive
        add     ax,FRICTION
        cmp     ax,0
        jle     .store
        xor     ax,ax
        jmp     short .store
.slowPositive:
        sub     ax,FRICTION
        jge     .store
        xor     ax,ax
.store:
        mov     [mario_vx],ax
        popa
        ret

HeroWallsX:
        pusha
        call    HeroHeight
        mov     dx,ax
        mov     ax,[mario_vx]
        test    ax,ax
        jz      .done
        js      .left
        mov     si,[mario_x]
        add     si,HB_RIGHT
        push    si
        push    word [mario_y]
        push    dx
        call    SolidInColumn
        test    ax,ax
        jz      .done
        and     si,0FFF0h
        sub     si,HB_RIGHT+1
        mov     [mario_x],si
        jmp     short .stop
.left:
        mov     si,[mario_x]
        add     si,HB_LEFT
        push    si
        push    word [mario_y]
        push    dx
        call    SolidInColumn
        test    ax,ax
        jz      .done
        and     si,0FFF0h
        add     si,TILE_SIZE-HB_LEFT
        mov     [mario_x],si
.stop:
        mov     byte [mario_xf],0
        mov     word [mario_vx],0
.done:
        popa
        ret

HeroJumpGravity:
        pusha
        cmp     byte [keys+SC_SPACE],0
        jne     .spaceHeld
        mov     byte [jump_lock],0
        mov     ax,[mario_vy]
        cmp     ax,JUMP_CUTOFF
        jge     .gravity
        mov     word [mario_vy],JUMP_CUTOFF
        jmp     short .gravity
.spaceHeld:
        cmp     byte [mario_ground],0
        je      .gravity
        cmp     byte [jump_lock],0
        jne     .gravity
        mov     word [mario_vy],JUMP_VEL
        mov     byte [mario_ground],0
        mov     byte [jump_lock],1
        SND     snd_jump                ; SOUND: jump
.gravity:
        mov     ax,[mario_vy]
        add     ax,GRAVITY
        cmp     ax,MAX_FALL
        jle     .store
        mov     ax,MAX_FALL
.store:
        mov     [mario_vy],ax
        popa
        ret

HeroFloorCeiling:
        pusha
        call    HeroHeight
        mov     dx,ax
        cmp     word [mario_vy],0
        jl      .rising
        mov     si,[mario_x]
        add     si,HB_LEFT
        push    si
        push    word [mario_y]
        call    IsSolid
        test    ax,ax
        jnz     .land
        mov     si,[mario_x]
        add     si,HB_RIGHT
        push    si
        push    word [mario_y]
        call    IsSolid
        test    ax,ax
        jnz     .land
        mov     byte [mario_ground],0
        jmp     short .done
.land:
        mov     ax,[mario_y]
        and     ax,0FFF0h
        mov     [mario_y],ax
        mov     byte [mario_yf],0
        mov     word [mario_vy],0
        mov     byte [mario_ground],1
        mov     byte [stomp_chain],0
        jmp     short .done
.rising:
        mov     byte [mario_ground],0
        mov     di,[mario_y]
        sub     di,dx
        mov     si,[mario_x]
        add     si,HB_CENTRE
        push    si
        push    di
        call    IsSolid
        test    ax,ax
        jz      .sides
        push    si
        push    di
        call    HitBlock
        jmp     short .bump
.sides:
        mov     si,[mario_x]
        add     si,HB_LEFT
        push    si
        push    di
        call    IsSolid
        test    ax,ax
        jnz     .bump
        mov     si,[mario_x]
        add     si,HB_RIGHT
        push    si
        push    di
        call    IsSolid
        test    ax,ax
        jz      .done
.bump:
        mov     ax,di
        and     ax,0FFF0h
        add     ax,TILE_SIZE
        add     ax,dx
        mov     [mario_y],ax
        mov     byte [mario_yf],0
        mov     word [mario_vy],0
.done:
        popa
        ret

UpdateHero:
        pusha
        mov     ax,[mario_y]
        mov     [mario_prev_y],ax
        call    HeroSteer
        push    word mario_x
        push    word mario_xf
        push    word [mario_vx]
        call    AddFixed
        call    HeroWallsX
        call    HeroJumpGravity
        push    word mario_y
        push    word mario_yf
        push    word [mario_vy]
        call    AddFixed
        call    HeroFloorCeiling
        popa
        ret

HitBlock:
        push    bp
        mov     bp,sp
        pusha
        mov     si,[bp+6]
        shr     si,4
        mov     di,[bp+4]
        shr     di,4
        push    word [bp+6]
        push    word [bp+4]
        call    GetTile
        cmp     ax,TILE_QCOIN
        je      .coin
        cmp     ax,TILE_QMUSH
        je      .mushroom
        cmp     ax,TILE_BRICK
        je      .brick
        SND     snd_bump                ; SOUND: bump on solid block
        jmp     short .done
.coin:
        push    si
        push    di
        push    word TILE_EMPTY
        call    SetTile
        call    AddCoin                 ; plays the coin sound
        mov     ax,si
        shl     ax,4
        mov     [pop_x],ax
        mov     ax,di
        shl     ax,4
        mov     [pop_y],ax
        mov     word [pop_t],16
        jmp     short .done
.mushroom:
        push    si
        push    di
        push    word TILE_EMPTY
        call    SetTile
        SND     snd_sprout              ; SOUND: mushroom appears
        mov     ax,si
        shl     ax,4
        push    ax
        mov     ax,di
        shl     ax,4
        push    ax
        call    SpawnMushroom
        jmp     short .done
.brick:
        cmp     byte [mario_form],0
        jne     .breakIt
        SND     snd_bump                ; small Mario just bumps
        jmp     short .done
.breakIt:
        push    si
        push    di
        push    word TILE_SKY
        call    SetTile
        SND     snd_break               ; SOUND: brick breaks
        push    word BRICK_PTS
        call    AddScore
.done:
        popa
        pop     bp
        ret     4

TouchTile:
        push    bp
        mov     bp,sp
        pusha
        push    word [bp+6]
        push    word [bp+4]
        call    GetTile
        cmp     ax,TILE_COIN
        je      .coin
        cmp     ax,TILE_POLE
        jne     .done
        mov     byte [flag_hit],1
        jmp     short .done
.coin:
        mov     ax,[bp+6]
        shr     ax,4
        push    ax
        mov     ax,[bp+4]
        shr     ax,4
        push    ax
        push    word TILE_SKY
        call    SetTile
        call    AddCoin
.done:
        popa
        pop     bp
        ret     4

TouchColumn:
        push    bp
        mov     bp,sp
        pusha
        push    word [bp+8]
        mov     ax,[bp+6]
        dec     ax
        push    ax
        call    TouchTile
        mov     ax,[bp+4]
        shr     ax,1
        mov     bx,[bp+6]
        sub     bx,ax
        push    word [bp+8]
        push    bx
        call    TouchTile
        mov     ax,[bp+6]
        sub     ax,[bp+4]
        push    word [bp+8]
        push    ax
        call    TouchTile
        popa
        pop     bp
        ret     6

CheckHeroTiles:
        pusha
        call    HeroHeight
        mov     dx,ax
        mov     ax,[mario_x]
        add     ax,HB_LEFT
        push    ax
        push    word [mario_y]
        push    dx
        call    TouchColumn
        mov     ax,[mario_x]
        add     ax,HB_RIGHT
        push    ax
        push    word [mario_y]
        push    dx
        call    TouchColumn
        popa
        ret

HurtHero:
        pusha
        cmp     word [mario_invuln],0
        jne     .done
        cmp     byte [mario_form],0
        je      .die
        mov     byte [mario_form],0
        mov     byte [mario_hp],1
        mov     word [mario_invuln],INVULN_FRAMES
        SND     snd_shrink              ; SOUND: power-down
        jmp     short .done
.die:
        push    word DEATH_HOP
        call    StartDeath
.done:
        popa
        ret

StartDeath:
        push    bp
        mov     bp,sp
        pusha
        cmp     byte [game_state],ST_PLAYING
        jne     .done
        mov     byte [game_state],ST_DYING
        SND     snd_death               ; SOUND: death jingle
        mov     word [state_timer],0
        mov     ax,[bp+4]
        mov     [death_kind],al
        mov     word [mario_vx],0
        mov     byte [mario_hp],0
        mov     word [mario_invuln],0
        mov     word [mario_vy],0
        cmp     ax,DEATH_PIT
        je      .done
        mov     word [mario_vy],DEATH_VEL
.done:
        popa
        pop     bp
        ret     2

CheckHeroDeath:
        pusha
        cmp     byte [game_state],ST_PLAYING
        jne     .done
        call    HeroHeight
        mov     dx,ax
        mov     ax,[mario_y]
        sub     ax,dx
        cmp     ax,PLAY_HEIGHT
        jl      .clock
        push    word DEATH_PIT
        call    StartDeath
        jmp     short .done
.clock:
        cmp     word [time_left],0
        jne     .done
        push    word DEATH_HOP
        call    StartDeath
.done:
        popa
        ret

UpdateCamera:
        pusha
        mov     ax,[mario_x]
        cmp     ax,HERO_MAX_X
        jle     .followCheck
        mov     word [mario_x],HERO_MAX_X
        mov     byte [mario_xf],0
        mov     word [mario_vx],0
        mov     ax,HERO_MAX_X
.followCheck:
        sub     ax,[camera_x]
        cmp     ax,FOLLOW_X
        jle     .leftWall
        mov     ax,[mario_x]
        sub     ax,FOLLOW_X
        cmp     ax,MAX_CAMERA
        jle     .notPastEnd
        mov     ax,MAX_CAMERA
.notPastEnd:
        cmp     ax,[camera_x]
        jle     .leftWall
        mov     [camera_x],ax
.leftWall:
        mov     ax,[mario_x]
        cmp     ax,[camera_x]
        jge     .done
        mov     ax,[camera_x]
        mov     [mario_x],ax
        mov     byte [mario_xf],0
        mov     word [mario_vx],0
.done:
        popa
        ret

; ===================== enemies =====================
SpawnMushroom:
        push    bp
        mov     bp,sp
        pusha
        mov     bx,ent_table
        mov     cx,ENT_COUNT
.find:
        cmp     byte [bx+E_TYPE],T_NONE
        je      .found
        add     bx,ENT_SIZE
        loop    .find
        jmp     short .done
.found:
        mov     byte [bx+E_TYPE],T_MUSH
        mov     byte [bx+E_STATE],S_WALK
        mov     ax,[bp+6]
        mov     [bx+E_X],ax
        mov     byte [bx+E_XF],0
        mov     byte [bx+E_DIR],1
        mov     ax,[bp+4]
        mov     [bx+E_Y],ax 
        mov     byte [bx+E_YF],0
        mov     byte [bx+E_TIMER],0
        mov     word [bx+E_VY],0
.done:
        popa
        pop     bp
        ret     4

EntityInteract:
        push    bp
        mov     bp,sp
        pusha
        mov     bx,[bp+4]
        cmp     byte [bx+E_TYPE],T_MUSH
        jne     .far13
        jmp     near .done
.far13:
        mov     si,ent_table
        mov     cx,ENT_COUNT
.loop:
        cmp     si,bx
        jne     .far12
        jmp     near .next
.far12:
        mov     al,[si+E_TYPE]
        cmp     al,T_GOOMBA
        je      .candidate
        cmp     al,T_KOOPA
        jne     .next
.candidate:
        mov     al,[si+E_STATE]
        cmp     al,S_WALK
        je      .test
        cmp     al,S_SHELL
        jne     .next
.test:
        mov     ax,[bx+E_X]
        inc     ax
        push    ax
        mov     ax,[bx+E_Y]
        sub     ax,TILE_SIZE
        push    ax
        push    word 14
        push    word 16
        mov     ax,[si+E_X]
        inc     ax
        push    ax
        mov     ax,[si+E_Y]
        sub     ax,TILE_SIZE
        push    ax
        push    word 14
        push    word 16
        call    RectOverlap
        test    ax,ax
        jz      .next
        cmp     byte [bx+E_STATE],S_SLIDE
        jne     .bump
        mov     byte [si+E_TYPE],T_NONE
        SND     snd_kick                ; SOUND: shell hits enemy
        push    word SHELL_KILL_PTS
        call    AddScore
        jmp     short .next
.bump:
        mov     ax,[si+E_X]
        cmp     ax,[bx+E_X]
        jl      .otherLeft
        cmp     byte [bx+E_DIR],0
        jl      .next
        neg     byte [bx+E_DIR]
        jmp     short .next
.otherLeft:
        cmp     byte [bx+E_DIR],0
        jge     .next
        neg     byte [bx+E_DIR]
.next:
        add     si,ENT_SIZE
        dec     cx
        jz      .far11
        jmp     near .loop
.far11:
.done:
        popa
        pop     bp
        ret     2

UpdateEntity:
        push    bp
        mov     bp,sp
        pusha
        mov     bx,[bp+4]
        cmp     byte [bx+E_TYPE],T_NONE
        jne     .far10
        jmp     near .done
.far10:
        mov     ax,[bx+E_X]
        sub     ax,[camera_x]
        cmp     ax,-3*TILE_SIZE
        jge     .far9
        jmp     near .remove
.far9:
        cmp     byte [bx+E_STATE],S_WAIT
        jne     .active
        cmp     ax,SCREEN_W+TILE_SIZE
        jl      .far8
        jmp     near .done
.far8:
        mov     byte [bx+E_STATE],S_WALK
.active:
        cmp     byte [bx+E_STATE],S_FLAT
        jne     .notFlat
        dec     byte [bx+E_TIMER]
        jz      .far7
        jmp     near .done
.far7:
        jmp     .remove
.notFlat:
        cmp     byte [bx+E_TIMER],0
        je      .noTimer
        dec     byte [bx+E_TIMER]
.noTimer:
        cmp     byte [bx+E_STATE],S_SHELL
        jne     .far6
        jmp     near .vertical
.far6:
        mov     si,GOOMBA_SPEED
        mov     di,1
        mov     al,[bx+E_TYPE]
        cmp     al,T_KOOPA
        jne     .notKoopa
        mov     si,KOOPA_SPEED
        cmp     byte [bx+E_STATE],S_SLIDE
        jne     .speedKnown
        mov     si,SHELL_SPEED
        mov     di,3
        jmp     short .speedKnown
.notKoopa:
        cmp     al,T_MUSH
        jne     .speedKnown
        mov     si,MUSH_SPEED
.speedKnown:
        mov     dx,[bx+E_X]
        cmp     byte [bx+E_DIR],0
        jl      .probeLeft
        add     dx,15
        add     dx,di
        jmp     short .probeY
.probeLeft:
        sub     dx,di
.probeY:
        mov     ax,[bx+E_Y]
        sub     ax,8
        push    dx
        push    ax
        call    IsSolid
        test    ax,ax
        jnz     .turn
        cmp     byte [bx+E_TYPE],T_KOOPA
        jne     .moveIt
        cmp     byte [bx+E_STATE],S_WALK
        jne     .moveIt
        cmp     word [bx+E_VY],0
        jne     .moveIt
        mov     dx,[bx+E_X]
        cmp     byte [bx+E_DIR],0
        jl      .edgeLeft
        add     dx,TILE_SIZE
        jmp     short .edgeTest
.edgeLeft:
        dec     dx
.edgeTest:
        push    dx
        push    word [bx+E_Y]
        call    IsSolid
        test    ax,ax
        jz      .turn
.moveIt:
        mov     ax,si
        cmp     byte [bx+E_DIR],0
        jge     .applySpeed
        neg     ax
.applySpeed:
        lea     dx,[bx+E_X]
        push    dx
        lea     dx,[bx+E_XF]
        push    dx
        push    ax
        call    AddFixed
        push    bx
        call    EntityInteract
        jmp     short .vertical
.turn:
        neg     byte [bx+E_DIR]
.vertical:
        mov     ax,[bx+E_VY]
        add     ax,GRAVITY
        cmp     ax,MAX_FALL
        jle     .speedOk
        mov     ax,MAX_FALL
.speedOk:
        mov     [bx+E_VY],ax
        lea     dx,[bx+E_Y]
        push    dx
        lea     dx,[bx+E_YF]
        push    dx
        push    ax
        call    AddFixed
        mov     ax,[bx+E_X]
        add     ax,8
        push    ax
        push    word [bx+E_Y]
        call    IsSolid
        test    ax,ax
        jz      .noLanding
        cmp     word [bx+E_VY],0
        jl      .noLanding
        mov     ax,[bx+E_Y]
        and     ax,0FFF0h
        mov     [bx+E_Y],ax
        mov     byte [bx+E_YF],0
        mov     word [bx+E_VY],0
.noLanding:
        cmp     word [bx+E_Y],PLAY_HEIGHT+TILE_SIZE
        jl      .done
.remove:
        mov     byte [bx+E_TYPE],T_NONE
.done:
        popa
        pop     bp
        ret     2

UpdateEntities:
        pusha
        mov     bx,ent_table
        mov     cx,ENT_COUNT
.loop:
        push    bx
        call    UpdateEntity
        add     bx,ENT_SIZE
        loop    .loop
        popa
        ret

StompEntity:
        push    bp
        mov     bp,sp
        pusha
        mov     bx,[bp+4]
        SND     snd_stomp               ; SOUND: stomp (1-UP overrides it)
        mov     al,[stomp_chain]
        cmp     al,10
        jae     .oneUp
        xor     ah,ah
        shl     ax,1
        mov     si,ax
        push    word [chain_points+si]
        call    AddScore
        jmp     short .count
.oneUp:
        call    AddLife
.count:
        cmp     byte [stomp_chain],200
        jae     .newState
        inc     byte [stomp_chain]
.newState:
        cmp     byte [bx+E_TYPE],T_GOOMBA
        jne     .koopa
        mov     byte [bx+E_STATE],S_FLAT
        mov     byte [bx+E_TIMER],FLAT_FRAMES
        jmp     short .bounce
.koopa:
        mov     byte [bx+E_STATE],S_SHELL
        mov     byte [bx+E_TIMER],KICK_GRACE
.bounce:
        mov     word [mario_vy],STOMP_BOUNCE
        mov     byte [mario_ground],0
        mov     ax,[bx+E_Y]
        sub     ax,TILE_SIZE
        mov     [mario_y],ax
        mov     byte [mario_yf],0
        popa
        pop     bp
        ret     2

KickShell:
        push    bp
        mov     bp,sp
        pusha
        mov     bx,[bp+4]
        SND     snd_kick                ; SOUND: kick
        push    word KICK_PTS
        call    AddScore
        mov     byte [bx+E_STATE],S_SLIDE
        mov     byte [bx+E_TIMER],KICK_GRACE
        mov     byte [bx+E_DIR],1
        mov     ax,[mario_x]
        cmp     ax,[bx+E_X]
        jl      .done
        mov     byte [bx+E_DIR],0FFh
.done:
        popa
        pop     bp
        ret     2

HeroVsEntity:
        push    bp
        mov     bp,sp
        pusha
        mov     bx,[bp+4]
        cmp     byte [bx+E_TYPE],T_NONE
        jne     .far5
        jmp     near .done
.far5:
        cmp     byte [bx+E_STATE],S_WAIT
        jne     .far4
        jmp     near .done
.far4:
        cmp     byte [bx+E_STATE],S_FLAT
        jne     .far3
        jmp     near .done
.far3:
        call    HeroHeight
        mov     dx,ax
        mov     ax,[mario_x]
        add     ax,HB_LEFT
        push    ax
        mov     ax,[mario_y]
        sub     ax,dx
        push    ax
        push    word HB_WIDTH
        push    dx
        mov     ax,[bx+E_X]
        inc     ax
        push    ax
        mov     ax,[bx+E_Y]
        sub     ax,TILE_SIZE
        push    ax
        push    word 14
        push    word 16
        call    RectOverlap
        test    ax,ax
        jz      .done
        cmp     byte [bx+E_TYPE],T_MUSH
        je      .mushroom
        cmp     byte [bx+E_TIMER],0
        jne     .done
        cmp     byte [bx+E_STATE],S_SHELL
        je      .kick
        cmp     word [mario_vy],0
        jle     .hurt
        mov     ax,[mario_prev_y]
        mov     cx,[bx+E_Y]
        sub     cx,8
        cmp     ax,cx
        jg      .hurt
        push    bx
        call    StompEntity
        jmp     short .done
.hurt:
        call    HurtHero
        jmp     short .done
.kick:
        push    bx
        call    KickShell
        jmp     short .done
.mushroom:
        SND     snd_powerup             ; SOUND: power-up
        push    word MUSH_PTS
        call    AddScore
        cmp     byte [mario_form],0
        jne     .removeMush
        mov     byte [mario_form],1
        mov     byte [mario_hp],2
.removeMush:
        mov     byte [bx+E_TYPE],T_NONE
.done:
        popa
        pop     bp
        ret     2

ResolveHeroEntities:
        pusha
        mov     bx,ent_table
        mov     cx,ENT_COUNT
.loop:
        push    bx
        call    HeroVsEntity
        add     bx,ENT_SIZE
        loop    .loop
        popa
        ret

DrawEntities:
        pusha
        mov     bx,ent_table
        mov     cx,ENT_COUNT
.loop:
        cmp     byte [bx+E_TYPE],T_NONE
        jne     .far2
        jmp     near .next
.far2:
        mov     ax,[bx+E_X]
        sub     ax,[camera_x]
        cmp     ax,-TILE_SIZE
        jle     .next
        cmp     ax,SCREEN_W
        jge     .next
        mov     dx,[bx+E_Y]
        sub     dx,TILE_SIZE
        xor     di,di
        mov     al,[bx+E_TYPE]
        cmp     al,T_KOOPA
        je      .koopa
        cmp     al,T_MUSH
        je      .mush
        mov     si,spr_goomba
        cmp     byte [bx+E_STATE],S_FLAT
        jne     .goombaWalk
        mov     si,spr_goomba_flat
        jmp     short .draw
.goombaWalk:
        mov     di,[anim_frame]
        shr     di,3
        and     di,1
        jmp     short .draw
.koopa:
        mov     si,spr_shell
        cmp     byte [bx+E_STATE],S_SHELL
        je      .draw
        cmp     byte [bx+E_STATE],S_SLIDE
        je      .draw
        mov     si,spr_koopa
        cmp     byte [bx+E_DIR],0
        jl      .draw
        mov     di,1
        jmp     short .draw
.mush:
        mov     si,spr_mushroom
.draw:
        mov     ax,[bx+E_X]
        sub     ax,[camera_x]
        push    ax
        push    dx
        push    si
        push    di
        call    DrawSprite
.next:
        add     bx,ENT_SIZE
        dec     cx
        jz      .far1
        jmp     near .loop
.far1:
        popa
        ret

; ===================== score =====================
AddScore:
        push    bp
        mov     bp,sp
        push    ax
        mov     ax,[bp+4]
        add     [score_lo],ax
        adc     word [score_hi],0
        cmp     word [score_hi],SCORE_MAX_HI
        ja      .clamp
        jb      .done
        cmp     word [score_lo],SCORE_MAX_LO
        jbe     .done
.clamp:
        mov     word [score_hi],SCORE_MAX_HI
        mov     word [score_lo],SCORE_MAX_LO
.done:
        pop     ax
        pop     bp
        ret     2

AddLife:
        cmp     word [lives],MAX_LIVES
        jae     .done
        inc     word [lives]
.done:
        SND     snd_1up                 ; SOUND: 1-UP
        ret

AddCoin:
        SND     snd_coin                ; SOUND: coin
        push    word COIN_PTS
        call    AddScore
        inc     word [coins]
        cmp     word [coins],COINS_FOR_LIFE
        jb      .done
        mov     word [coins],0
        call    AddLife
.done:
        ret

DrawHUD:
        pusha
        push    word 0
        push    word 0
        push    word SCREEN_W
        push    word HUD_HEIGHT
        push    word COL_BLACK
        call    FillRect
        push    word 4
        push    word 0
        push    word txt_score
        push    word COL_YELLOW
        push    word 1
        call    DrawText
        push    word 64
        push    word 0
        push    word txt_coins
        push    word COL_YELLOW
        push    word 1
        call    DrawText
        push    word 116
        push    word 0
        push    word txt_world
        push    word COL_YELLOW
        push    word 1
        call    DrawText
        push    word 170
        push    word 0
        push    word txt_time
        push    word COL_YELLOW
        push    word 1
        call    DrawText
        push    word 214
        push    word 0
        push    word txt_lives
        push    word COL_YELLOW
        push    word 1
        call    DrawText
        push    word 266
        push    word 0
        push    word txt_health
        push    word COL_YELLOW
        push    word 1
        call    DrawText
        push    word 4
        push    word 8
        push    word [score_lo]
        push    word [score_hi]
        push    word 6
        push    word COL_HUD_TEXT
        call    DrawNumber
        push    word 64
        push    word 8
        push    word txt_x
        push    word COL_HUD_TEXT
        push    word 1
        call    DrawText
        push    word 72
        push    word 8
        push    word [coins]
        push    word 0
        push    word 2
        push    word COL_HUD_TEXT
        call    DrawNumber
        push    word 116
        push    word 8
        push    word txt_world_val
        push    word COL_HUD_TEXT
        push    word 1
        call    DrawText
        push    word 170
        push    word 8
        push    word [time_left]
        push    word 0
        push    word 3
        push    word COL_HUD_TEXT
        call    DrawNumber
        push    word 214
        push    word 8
        push    word txt_x
        push    word COL_HUD_TEXT
        push    word 1
        call    DrawText
        push    word 222
        push    word 8
        push    word [lives]
        push    word 0
        push    word 2
        push    word COL_HUD_TEXT
        call    DrawNumber
        mov     ax,heart_full
        cmp     byte [mario_hp],1
        jae     .heart1
        mov     ax,heart_empty
.heart1:
        push    word 270
        push    word 8
        push    ds
        push    ax
        push    word COL_RED
        push    word 1
        call    DrawGlyph
        mov     ax,heart_full
        cmp     byte [mario_hp],2
        jae     .heart2
        mov     ax,heart_empty
.heart2:
        push    word 282
        push    word 8
        push    ds
        push    ax
        push    word COL_RED
        push    word 1
        call    DrawGlyph
        popa
        ret

; ===================== states =====================
ResetLevel:
        pusha
        call    ResetMap
        mov     si,ent_orig
        mov     di,ent_table
        mov     cx,ENT_COUNT*ENT_SIZE
        cld
        rep     movsb
        mov     word [camera_x],0
        mov     word [mario_x],HERO_START_X
        mov     byte [mario_xf],0
        mov     word [mario_y],HERO_START_Y
        mov     byte [mario_yf],0
        mov     word [mario_prev_y],HERO_START_Y
        mov     word [mario_vx],0
        mov     word [mario_vy],0
        mov     byte [mario_face],0
        mov     byte [mario_ground],0
        mov     byte [mario_form],0
        mov     byte [mario_hp],1
        mov     word [mario_invuln],0
        mov     byte [stomp_chain],0
        mov     byte [jump_lock],1
        mov     byte [mario_visible],1
        mov     word [time_left],START_TIME
        mov     word [clock_accum],0
        mov     byte [flag_hit],0
        mov     word [flag_y],FLAG_START_Y
        mov     word [pop_t],0
        mov     byte [bonus_paid],0
        mov     byte [win_phase],0
        popa
        ret

NewGame:
        mov     word [score_lo],0
        mov     word [score_hi],0
        mov     word [coins],0
        mov     word [lives],START_LIVES
        call    ResetLevel
        ret

UpdateClock:
        pusha
        mov     ax,[frame_ticks]
        cmp     ax,5
        jbe     .add
        mov     ax,5
.add:
        add     [clock_accum],ax
.second:
        cmp     word [clock_accum],FRAME_RATE
        jb      .done
        sub     word [clock_accum],FRAME_RATE
        cmp     word [time_left],0
        je      .second
        dec     word [time_left]
        jmp     short .second
.done:
        popa
        ret

DrawHero:
        pusha
        cmp     byte [mario_visible],0
        jne     .far15
        jmp     near .done
.far15:
        test    word [mario_invuln],1
        jz      .far14
        jmp     near .done
.far14:
        xor     cx,cx
        cmp     byte [game_state],ST_DYING
        je      .jump
        cmp     byte [mario_ground],0
        je      .jump
        cmp     word [mario_vx],0
        je      .pose
        test    word [anim_frame],4
        jz      .pose
        mov     cx,1
        jmp     short .pose
.jump:
        mov     cx,2
.pose:
        shl     cx,1
        mov     bx,[mario_x]
        sub     bx,[camera_x]
        xor     di,di
        cmp     byte [mario_face],0
        je      .facingRight
        mov     di,1
.facingRight:
        mov     si,cx
        cmp     byte [mario_form],0
        jne     .super
        mov     ax,[mario_y]
        sub     ax,TILE_SIZE
        push    bx
        push    ax
        push    word [pose_small+si]
        push    di
        call    DrawSprite
        jmp     short .done
.super:
        mov     ax,[mario_y]
        sub     ax,2*TILE_SIZE
        push    bx
        push    ax
        push    word spr_super_head
        push    di
        call    DrawSprite
        mov     ax,[mario_y]
        sub     ax,TILE_SIZE
        push    bx
        push    ax
        push    word [pose_super+si]
        push    di
        call    DrawSprite
.done:
        popa
        ret

DrawFlag:
        pusha
        mov     ax,POLE_X-8
        sub     ax,[camera_x]
        push    ax
        push    word [flag_y]
        push    word spr_flag
        push    word 0
        call    DrawSprite
        popa
        ret

DrawCoinPop:
        pusha
        mov     cx,[pop_t]
        test    cx,cx
        jz      .done
        mov     ax,16
        sub     ax,cx
        mov     dx,ax
        shl     ax,1
        add     ax,dx
        mov     dx,[pop_y]
        sub     dx,TILE_SIZE
        sub     dx,ax
        mov     ax,[pop_x]
        sub     ax,[camera_x]
        push    ax
        push    dx
        push    word spr_coin
        push    word 0
        call    DrawSprite
        dec     word [pop_t]
.done:
        popa
        ret

DrawGameFrame:
        pusha
        push    word COL_SKY
        call    BufferClear
        call    DrawMap
        call    DrawFlag
        call    DrawCoinPop
        call    DrawEntities
        call    DrawHero
        push    word 0
        push    word PLAY_HEIGHT
        push    word SCREEN_W
        push    word SCREEN_H-PLAY_HEIGHT
        push    word COL_BLACK
        call    FillRect
        call    DrawHUD
        popa
        ret

StartWin:
        pusha
        mov     ax,[mario_y]
        dec     ax
        shr     ax,4
        cmp     ax,9
        jbe     .rowOk
        mov     ax,9
.rowOk:
        shl     ax,1
        mov     si,ax
        mov     ax,[pole_points+si]
        mov     [flag_points],ax
        push    ax
        call    AddScore
        mov     byte [game_state],ST_WIN
        SND     snd_win                 ; SOUND: pole slide + fanfare
        mov     byte [win_phase],0
        mov     word [state_timer],0
        mov     word [mario_x],POLE_X-6
        mov     byte [mario_xf],0
        mov     word [mario_vx],0
        mov     word [mario_vy],0
        mov     byte [mario_ground],0
        mov     byte [mario_face],0
        popa
        ret

StartComplete:
        pusha
        mov     ax,[time_left]
        mov     bx,TIME_BONUS_PTS
        mul     bx
        mov     [time_bonus],ax
        push    ax
        call    AddScore
        mov     byte [game_state],ST_COMPLETE
        mov     word [state_timer],0
        popa
        ret

StatePlaying:
        pusha
        push    word SC_P
        call    WasPressed
        test    ax,ax
        jz      .notPause
        mov     byte [game_state],ST_PAUSED
        SND     snd_pause
        jmp     .done
.notPause:
        push    word SC_ESC
        call    WasPressed
        test    ax,ax
        jz      .debugKeys
        mov     byte [game_state],ST_TITLE
        jmp     .done
.debugKeys:
        push    word SC_F1
        call    WasPressed
        test    ax,ax
        jz      .f2
        mov     word [time_left],5
        mov     word [clock_accum],0
.f2:
        push    word SC_F2
        call    WasPressed
        test    ax,ax
        jz      .f3
        mov     word [coins],99
.f3:
        push    word SC_F3
        call    WasPressed
        test    ax,ax
        jz      .f4
        mov     word [mario_x],880
        mov     byte [mario_xf],0
        mov     word [mario_y],GROUND_Y
        mov     word [mario_vy],0
.f4:
        push    word SC_F4
        call    WasPressed
        test    ax,ax
        jz      .frame
        mov     byte [mario_form],1
        mov     byte [mario_hp],2
.frame:
        inc     word [anim_frame]
        call    UpdateHero
        call    UpdateEntities
        call    ResolveHeroEntities
        call    CheckHeroTiles
        call    UpdateClock
        cmp     word [mario_invuln],0
        je      .noInvuln
        dec     word [mario_invuln]
.noInvuln:
        call    CheckHeroDeath
        cmp     byte [flag_hit],0
        je      .camera
        cmp     byte [game_state],ST_PLAYING
        jne     .camera
        call    StartWin
.camera:
        call    UpdateCamera
        call    DrawGameFrame
        call    BufferToScreen
.done:
        popa
        ret

StatePaused:
        pusha
        push    word SC_P
        call    WasPressed
        test    ax,ax
        jz      .notResume
        mov     byte [game_state],ST_PLAYING
        SND     snd_pause
        jmp     .done
.notResume:
        push    word SC_ESC
        call    WasPressed
        test    ax,ax
        jz      .overlay
        mov     byte [game_state],ST_TITLE
        jmp     .done
.overlay:
        push    word 56
        push    word 68
        push    word 208
        push    word 60
        push    word COL_WHITE
        call    FillRect
        push    word 60
        push    word 72
        push    word 200
        push    word 52
        push    word COL_BLACK
        call    FillRect
        push    word 80
        push    word txt_paused
        push    word COL_YELLOW
        push    word 2
        call    DrawTextCentered
        push    word 104
        push    word txt_resume
        push    word COL_WHITE
        push    word 1
        call    DrawTextCentered
        call    BufferToScreen
.done:
        popa
        ret

StateDying:
        pusha
        inc     word [state_timer]
        inc     word [anim_frame]
        mov     ax,[mario_vy]
        add     ax,GRAVITY
        cmp     ax,MAX_FALL
        jle     .speedOk
        mov     ax,MAX_FALL
.speedOk:
        mov     [mario_vy],ax
        push    word mario_y
        push    word mario_yf
        push    ax
        call    AddFixed
        call    DrawGameFrame
        call    BufferToScreen
        cmp     word [state_timer],DYING_FRAMES
        jb      .done
        dec     word [lives]
        mov     word [state_timer],0
        mov     byte [game_state],ST_LIFELOST
        cmp     word [lives],0
        ja      .done
        mov     byte [game_state],ST_GAMEOVER
        SND     snd_gameover            ; SOUND: game over
.done:
        popa
        ret

StateLifeLost:
        pusha
        inc     word [state_timer]
        push    word COL_BLACK
        call    BufferClear
        push    word 60
        push    word txt_lifelost
        push    word COL_WHITE
        push    word 2
        call    DrawTextCentered
        push    word 128
        push    word 92
        push    word spr_mario_stand
        push    word 0
        call    DrawSprite
        push    word 152
        push    word 96
        push    word txt_x
        push    word COL_WHITE
        push    word 2
        call    DrawText
        push    word 176
        push    word 100
        push    word [lives]
        push    word 0
        push    word 2
        push    word COL_WHITE
        call    DrawNumber
        call    BufferToScreen
        cmp     word [state_timer],LIFELOST_FRAMES
        jb      .done
        call    ResetLevel
        mov     byte [game_state],ST_PLAYING
.done:
        popa
        ret

StateWin:
        pusha
        inc     word [anim_frame]
        cmp     word [flag_y],FLAG_END_Y
        jge     .flagDown
        add     word [flag_y],SLIDE_SPEED
.flagDown:
        cmp     byte [win_phase],0
        jne     .walk
        add     word [mario_y],SLIDE_SPEED
        cmp     word [mario_y],POLE_BASE_Y
        jl      .draw
        mov     byte [win_phase],1
        mov     word [state_timer],0
        mov     word [mario_y],GROUND_Y
        mov     word [mario_x],POLE_X+TILE_SIZE
        mov     byte [mario_ground],1
        mov     word [mario_vx],0180h
        jmp     short .draw
.walk:
        inc     word [state_timer]
        push    word mario_x
        push    word mario_xf
        push    word 0180h
        call    AddFixed
        cmp     word [state_timer],WIN_WALK_FRAMES
        jb      .draw
        mov     byte [mario_visible],0
        call    StartComplete
.draw:
        call    DrawGameFrame
        call    BufferToScreen
        popa
        ret

StateComplete:
        pusha
        push    word SC_ENTER
        call    WasPressed
        test    ax,ax
        jz      .draw
        mov     byte [game_state],ST_TITLE
        jmp     .done
.draw:
        push    word COL_BLACK
        call    BufferClear
        push    word 24
        push    word txt_clear
        push    word COL_YELLOW
        push    word 2
        call    DrawTextCentered
        push    word 72
        push    word 64
        push    word txt_score
        push    word COL_WHITE
        push    word 1
        call    DrawText
        push    word 176
        push    word 64
        push    word [score_lo]
        push    word [score_hi]
        push    word 6
        push    word COL_WHITE
        call    DrawNumber
        push    word 72
        push    word 80
        push    word txt_coins
        push    word COL_WHITE
        push    word 1
        call    DrawText
        push    word 176
        push    word 80
        push    word [coins]
        push    word 0
        push    word 2
        push    word COL_WHITE
        call    DrawNumber
        push    word 40
        push    word 104
        push    word txt_timeleft
        push    word COL_GREEN
        push    word 1
        call    DrawText
        push    word 120
        push    word 104
        push    word [time_left]
        push    word 0
        push    word 3
        push    word COL_GREEN
        call    DrawNumber
        push    word 152
        push    word 104
        push    word txt_times50
        push    word COL_GREEN
        push    word 1
        call    DrawText
        push    word 208
        push    word 104
        push    word [time_bonus]
        push    word 0
        push    word 5
        push    word COL_GREEN
        call    DrawNumber
        push    word 150
        push    word txt_enter
        push    word COL_WHITE
        push    word 1
        call    DrawTextCentered
        call    BufferToScreen
.done:
        popa
        ret

StateGameOver:
        pusha
        push    word SC_ENTER
        call    WasPressed
        test    ax,ax
        jz      .draw
        mov     byte [game_state],ST_TITLE
        jmp     .done
.draw:
        push    word COL_BLACK
        call    BufferClear
        push    word 52
        push    word txt_gameover
        push    word COL_RED
        push    word 3
        call    DrawTextCentered
        push    word 100
        push    word txt_final
        push    word COL_WHITE
        push    word 1
        call    DrawTextCentered
        push    word 116
        push    word 116
        push    word [score_lo]
        push    word [score_hi]
        push    word 6
        push    word COL_YELLOW
        call    DrawNumber
        push    word 150
        push    word txt_enter
        push    word COL_WHITE
        push    word 1
        call    DrawTextCentered
        call    BufferToScreen
.done:
        popa
        ret

StateTitle:
        pusha
        push    word SC_UP
        call    WasPressed
        test    ax,ax
        jz      .notUp
        mov     byte [menu_sel],0
        SND     snd_blip
.notUp:
        push    word SC_DOWN
        call    WasPressed
        test    ax,ax
        jz      .notDown
        mov     byte [menu_sel],1
        SND     snd_blip
.notDown:
        push    word SC_ESC
        call    WasPressed
        test    ax,ax
        jz      .notEsc
        mov     byte [game_state],ST_EXIT
        jmp     .done
.notEsc:
        push    word SC_ENTER
        call    WasPressed
        test    ax,ax
        jz      .draw
        cmp     byte [menu_sel],0
        jne     .exit
        call    NewGame
        mov     byte [game_state],ST_PLAYING
        SND     snd_start
        jmp     .done
.exit:
        mov     byte [game_state],ST_EXIT
        jmp     .done
.draw:
        push    word COL_SKY
        call    BufferClear
        xor     si,si
.ground:
        push    si
        push    word 176
        push    word spr_ground
        call    DrawTileFast
        add     si,TILE_SIZE
        cmp     si,SCREEN_W
        jb      .ground
        push    word 24
        push    word 160
        push    word spr_mario_stand
        push    word 0
        call    DrawSprite
        push    word 280
        push    word 160
        push    word spr_goomba
        push    word 0
        call    DrawSprite
        push    word 248
        push    word 160
        push    word spr_koopa
        push    word 0
        call    DrawSprite
        push    word 216
        push    word 160
        push    word spr_mushroom
        push    word 0
        call    DrawSprite
        push    word 16
        push    word txt_title1
        push    word COL_RED
        push    word 3
        call    DrawTextCentered
        push    word 44
        push    word txt_title2
        push    word COL_YELLOW
        push    word 3
        call    DrawTextCentered
        push    word 76
        push    word txt_course
        push    word COL_WHITE
        push    word 1
        call    DrawTextCentered
        mov     ax,COL_WHITE
        cmp     byte [menu_sel],0
        jne     .startColour
        mov     ax,COL_YELLOW
.startColour:
        push    word 96
        push    word txt_start
        push    ax
        push    word 2
        call    DrawTextCentered
        mov     ax,COL_WHITE
        cmp     byte [menu_sel],1
        jne     .exitColour
        mov     ax,COL_YELLOW
.exitColour:
        push    word 118
        push    word txt_exit
        push    ax
        push    word 2
        call    DrawTextCentered
        mov     dx,96
        mov     bx,56
        cmp     byte [menu_sel],0
        je      .marker
        mov     dx,118
        mov     bx,104
.marker:
        push    bx
        push    dx
        push    word txt_marker
        push    word COL_YELLOW
        push    word 2
        call    DrawText
        push    word 140
        push    word txt_team1
        push    word COL_WHITE
        push    word 1
        call    DrawTextCentered
        push    word 149
        push    word txt_team2
        push    word COL_WHITE
        push    word 1
        call    DrawTextCentered
        push    word 158
        push    word txt_team3
        push    word COL_WHITE
        push    word 1
        call    DrawTextCentered
        push    word 190
        push    word txt_help
        push    word COL_GRAY
        push    word 1
        call    DrawTextCentered
        call    BufferToScreen
.done:
        popa
        ret

; ===================== main =====================
ReserveMemory:
        push    ax
        push    bx
        mov     bx,1000h
        mov     ah,4Ah
        int     21h
        jc      .done
        mov     bx,BUF_PARAS
        mov     ah,48h
        int     21h
        jc      .done
        mov     [bufseg],ax
        clc
.done:
        pop     bx
        pop     ax
        ret

MainLoop:
        pusha
.wait:
        hlt
        mov     ax,[tick_count]
        cmp     ax,[last_tick]
        je      .wait
        mov     bx,ax
        sub     ax,[last_tick]
        mov     [frame_ticks],ax
        mov     [last_tick],bx
        call    SnapshotKeys
        cmp     byte [keys_ev+SC_M],0   ; M = sound on/off
        je      .noMute
        xor     byte [snd_on],1
        jnz     .noMute
        mov     word [snd_ptr],0
        call    SpeakerOff
.noMute:
        mov     bl,[game_state]
        cmp     bl,ST_EXIT
        je      .leave
        xor     bh,bh
        shl     bx,1
        call    [state_table+bx]
        call    UpdateSound             ; advance the current sound by 1 frame
        cmp     byte [game_state],ST_EXIT
        jne     .wait
.leave:
        popa
        ret

Main:
        cld
        call    ReserveMemory
        jc      NoMemory
        call    InitFont
        call    ArtInit
        push    word 13h
        call    SetVideoMode
        call    SetPalette
        mov     ax,[tick_count]
        mov     [last_tick],ax
        call    InstallInterrupts
        mov     byte [game_state],ST_TITLE
        call    MainLoop
        call    SpeakerOff              ; never leave the speaker buzzing
        call    RestoreInterrupts
        push    word 3
        call    SetVideoMode
        mov     ax,[bufseg]
        mov     es,ax
        mov     ah,49h
        int     21h
        push    cs
        pop     es
        mov     ax,4C00h
        int     21h

NoMemory:
        mov     dx,txt_nomem
        mov     ah,09h
        int     21h
        mov     ax,4C01h
        int     21h

; ===================== data =====================
bufseg          dw      0
font_seg        dw      0
font_off        dw      0
old_kbd         dd      0
old_tmr         dd      0

tick_count      dw      0
tick_acc        dw      0
keys            times 128 db 0
keys_new        times 128 db 0
keys_ev         times 128 db 0

last_tick       dw      0
frame_ticks     dw      1
anim_frame      dw      0
game_state      db      ST_TITLE
state_timer     dw      0
menu_sel        db      0
death_kind      db      DEATH_HOP
win_phase       db      0

mario_x         dw      HERO_START_X
mario_xf        db      0
mario_y         dw      HERO_START_Y
mario_yf        db      0
mario_prev_y    dw      HERO_START_Y
mario_vx        dw      0
mario_vy        dw      0
mario_face      db      0
mario_ground    db      0
mario_form      db      0
mario_hp        db      1
mario_invuln    dw      0
stomp_chain     db      0
jump_lock       db      0
mario_visible   db      1
camera_x        dw      0

score_lo        dw      0
score_hi        dw      0
coins           dw      0
lives           dw      START_LIVES
time_left       dw      START_TIME
clock_accum     dw      0
time_bonus      dw      0
flag_points     dw      0
flag_hit        db      0
flag_y          dw      36
bonus_paid      db      0

pop_x           dw      0
pop_y           dw      0
pop_t           dw      0

; ---- sound state ----
snd_ptr         dw      0               ; next note (0 = silent)
snd_left        dw      0               ; frames left in the current note
snd_on          db      1               ; 1 = sound enabled (M toggles)

chain_points    dw      100,200,400,500,800,1000,2000,4000,5000,8000
pole_points     dw      5000,5000,5000,5000,2000,800,400,400,100,100

tile_art        dw      0,spr_ground,spr_brick,spr_qblock,spr_qblock
                dw      spr_emptyblock
                dw      spr_pipe_tl,spr_pipe_tr,spr_pipe_bl,spr_pipe_br
                dw      spr_stair,spr_coin,spr_pole

state_table     dw      StateTitle,StatePlaying,StatePaused,StateDying
                dw      StateLifeLost,StateWin,StateComplete,StateGameOver

art_palette     times 128 db 0

palette_table:
        db      32, 23, 37, 63
        db      33, 50, 22,  8
        db      34, 24, 10,  2
        db      35, 58, 40, 12
        db      36,  4, 40,  4
        db      37, 30, 58, 16
        db      38, 58,  8,  4
        db      39, 62, 46, 28
        db      40, 30, 16,  2
        db      41,  6, 12, 52
        db      42, 44, 26,  8
        db      43, 63, 52,  4
        db      44, 46, 32,  0
        db      0FFh

heart_full      db      066h,0FFh,0FFh,0FFh,07Eh,03Ch,018h,000h
heart_empty     db      066h,099h,081h,081h,042h,024h,018h,000h

; ---- sound tables: dw divisor, frames (30 frames = 1 s); 0,0 ends ----
snd_jump        dw      2033,1, 1710,1, 1356,1, 1140,1, 1016,2, 0,0
snd_coin        dw      1208,2, 905,8, 0,0
snd_stomp       dw      2712,2, 1810,2, 0,0
snd_kick        dw      1356,1, 1140,1, 905,3, 0,0
snd_bump        dw      5996,3, 0,0
snd_break       dw      5996,1, 2712,1, 4554,1, 3044,1, 5996,2, 0,0
snd_sprout      dw      2281,2, 1810,2, 1522,2, 1140,2, 905,2, 761,3, 0,0
snd_powerup     dw      2281,2, 1810,2, 1522,2, 1140,2, 905,2, 761,2, 1140,2, 761,5, 0,0
snd_shrink      dw      1140,2, 1356,2, 1522,2, 1810,2, 2281,2, 3044,4, 0,0
snd_1up         dw      1810,3, 1522,3, 905,3, 1140,3, 1016,3, 761,6, 0,0
snd_death       dw      1710,3, 2033,3, 2415,3, 3044,4, 4554,10, 0,0
snd_win         dw      761,2, 905,2, 1016,2, 1140,2, 1208,2, 1356,2
                dw      1522,2, 1710,2, 1810,2, 2033,2, 2281,2, 2415,2
                dw      0,3
                dw      2281,3, 1810,3, 1522,3, 1140,6, 1522,3, 1140,12, 0,0
snd_gameover    dw      1140,4, 1522,4, 1810,4, 2281,8, 1810,4, 2281,4, 3044,16, 0,0
snd_blip        dw      1522,1, 0,0
snd_start       dw      1810,2, 1522,2, 1140,2, 905,5, 0,0
snd_pause       dw      1522,2, 0,1, 1140,3, 0,0

txt_score       db      "SCORE",0
txt_coins       db      "COINS",0
txt_world       db      "WORLD",0
txt_world_val   db      "1-1",0
txt_time        db      "TIME",0
txt_lives       db      "LIVES",0
txt_health      db      "HEALTH",0
txt_x           db      "x",0
txt_title1      db      "SUPER MARIO",0
txt_title2      db      "ENGINE",0
txt_course      db      "EL2003 COAL - BCS FALL 2026",0
txt_start       db      "START GAME",0
txt_exit        db      "EXIT",0
txt_marker      db      ">",0
txt_help        db      "M = SOUND ON/OFF",0
txt_team1       db      "RIDA          25F-0751",0
txt_team2       db      "HAMNA      25F-0536",0
txt_team3       db      "AZKA      25F-0610",0
txt_paused      db      "PAUSED",0
txt_resume      db      "P = RESUME  ESC = TITLE",0
txt_lifelost    db      "WORLD 1-1",0
txt_gameover    db      "GAME OVER",0
txt_final       db      "FINAL SCORE",0
txt_enter       db      "PRESS ENTER",0
txt_clear       db      "COURSE CLEAR!",0
txt_timeleft    db      "TIME LEFT",0
txt_times50     db      "x 50 =",0
txt_bonus       db      "TIME BONUS",0
txt_nomem       db      "Not enough memory.",13,10,"$"

; ===================== level map (60 x 12, never modified) =====================
; 0 sky 1 ground 2 brick 3 ?coin 4 ?mushroom 5 empty 6-9 pipe 10 stair 11 coin 12 pole
level_orig:
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,12, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,12, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,12, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,11,11
        db      11, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,12, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 3, 0, 4, 0, 2, 2, 2, 0, 0, 0, 0, 0
        db       0, 0, 0, 0, 3, 0, 0, 0, 0, 0, 0, 3, 0, 0, 0, 0, 0, 0, 0, 0
        db       0, 0, 0, 0,11,11,11, 0, 4, 0, 0, 0, 0,10, 0, 0,12, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 6, 7, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 2
        db       2, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,10,10, 0, 0,12, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        db       6, 7, 0,11,11,11, 0, 8, 9, 0, 0, 0, 0,11,11, 0, 0, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,10,10,10, 0, 0,12, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        db       8, 9, 0, 0, 0, 0, 0, 8, 9, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        db       0, 0, 0, 0, 0, 0, 0, 0, 0, 0,10,10,10,10, 0, 0,10, 0, 0, 0
        db       1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1
        db       1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 1, 1, 1, 1, 1
        db       1, 1, 1, 1, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1
        db       1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1
        db       1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 1, 1, 1, 1, 1
        db       1, 1, 1, 1, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1
level_work      times MAP_BYTES db 0

%macro ENTITY 4
        db      %1, S_WAIT
        dw      %2
        db      0, %4
        dw      %3
        db      0, 0
        dw      0
        times 4 db 0
%endmacro

ent_orig:
        ENTITY  T_GOOMBA, 16*16, 160, 0FFh
        ENTITY  T_GOOMBA, 18*16, 160, 0FFh
        ENTITY  T_KOOPA,  31*16, 160, 0FFh
        ENTITY  T_GOOMBA, 36*16, 160, 0FFh
        ENTITY  T_GOOMBA, 49*16, 160, 0FFh
        ENTITY  T_KOOPA,  47*16, 160, 0FFh
        times   4*ENT_SIZE db 0
ent_table       times ENT_COUNT*ENT_SIZE db 0

pose_small      dw      spr_mario_stand,spr_mario_run,spr_mario_jump
pose_super      dw      spr_super_stand,spr_super_run,spr_super_jump

art_legend:
        db      '.', 0
        db      'k', 16
        db      'w', 15
        db      'r', 38
        db      's', 39
        db      'n', 40
        db      'b', 41
        db      'y', 43
        db      'g', 36
        db      'l', 37
        db      'o', 33
        db      'd', 34
        db      't', 35
        db      'p', 42
        db      'a', 24
        db      'e', 20
        db      'q', 44
        db      'C', 32
        db      0

art_begin:

spr_ground:
        db      "llllllllllllllll"
        db      "lgllgllllgllgllg"
        db      "oooooooooooooooo"
        db      "ooodoooooooooodo"
        db      "oooooooodooooooo"
        db      "ooooooooooooodoo"
        db      "oooodooooooooooo"
        db      "oooooooooodooooo"
        db      "oooooooooooooooo"
        db      "dooooooooooooooo"
        db      "ooooooodoooooooo"
        db      "oooooooooooodooo"
        db      "ooooodoooooooooo"
        db      "oooooooooooooooo"
        db      "ooodooooooodoooo"
        db      "oooooooooooooooo"

spr_brick:
        db      "dddddddddddddddd"
        db      "ooooooodoooooooo"
        db      "ooooooodoooooooo"
        db      "ooooooodoooooooo"
        db      "dddddddddddddddd"
        db      "oooodooooooodooo"
        db      "oooodooooooodooo"
        db      "oooodooooooodooo"
        db      "dddddddddddddddd"
        db      "ooooooodoooooooo"
        db      "ooooooodoooooooo"
        db      "ooooooodoooooooo"
        db      "dddddddddddddddd"
        db      "oooodooooooodooo"
        db      "oooodooooooodooo"
        db      "oooodooooooodooo"

spr_qblock:
        db      "qqqqqqqqqqqqqqqq"
        db      "qyyyyyyyyyyyyyyq"
        db      "qyqyyyyyyyyyyqyq"
        db      "qyyyykkkkkkyyyyq"
        db      "qyyykkyyyykkyyyq"
        db      "qyyykkyyyykkyyyq"
        db      "qyyyyyyyyykkyyyq"
        db      "qyyyyyyyykkyyyyq"
        db      "qyyyyyyykkyyyyyq"
        db      "qyyyyyyykkyyyyyq"
        db      "qyyyyyyyyyyyyyyq"
        db      "qyyyyyyykkyyyyyq"
        db      "qyyyyyyykkyyyyyq"
        db      "qyqyyyyyyyyyyqyq"
        db      "qyyyyyyyyyyyyyyq"
        db      "qqqqqqqqqqqqqqqq"

spr_emptyblock:
        db      "dddddddddddddddd"
        db      "dnnnnnnnnnnnnnnd"
        db      "dnnnnnnnnnnnnnnd"
        db      "dnnnnnnnnnnnnnnd"
        db      "dnnnnnnnnnnnnnnd"
        db      "dnnnnnnnnnnnnnnd"
        db      "dnnnnnnnnnnnnnnd"
        db      "dnnnnnnnnnnnnnnd"
        db      "dnnnnnnnnnnnnnnd"
        db      "dnnnnnnnnnnnnnnd"
        db      "dnnnnnnnnnnnnnnd"
        db      "dnnnnnnnnnnnnnnd"
        db      "dnnnnnnnnnnnnnnd"
        db      "dnnnnnnnnnnnnnnd"
        db      "dnnnnnnnnnnnnnnd"
        db      "dddddddddddddddd"

spr_pipe_tl:
        db      "kkkkkkkkkkkkkkkk"
        db      "kllllllggggggggg"
        db      "kllllllggggggggg"
        db      "kllllllggggggggg"
        db      "kllllllggggggggg"
        db      "kllllllggggggggg"
        db      "kllllllggggggggg"
        db      "kllllllggggggggg"
        db      "kllllllggggggggg"
        db      "kllllllggggggggg"
        db      "kllllllggggggggg"
        db      "kllllllggggggggg"
        db      "kllllllggggggggg"
        db      "kllllllggggggggg"
        db      "kllllllggggggggg"
        db      "kkkkkkkkkkkkkkkk"

spr_pipe_tr:
        db      "kkkkkkkkkkkkkkkk"
        db      "gggggggggggggggk"
        db      "gggggggggggggggk"
        db      "gggggggggggggggk"
        db      "gggggggggggggggk"
        db      "gggggggggggggggk"
        db      "gggggggggggggggk"
        db      "gggggggggggggggk"
        db      "gggggggggggggggk"
        db      "gggggggggggggggk"
        db      "gggggggggggggggk"
        db      "gggggggggggggggk"
        db      "gggggggggggggggk"
        db      "gggggggggggggggk"
        db      "gggggggggggggggk"
        db      "kkkkkkkkkkkkkkkk"

spr_pipe_bl:
        db      "CCkllllllggggggg"
        db      "CCkllllllggggggg"
        db      "CCkllllllggggggg"
        db      "CCkllllllggggggg"
        db      "CCkllllllggggggg"
        db      "CCkllllllggggggg"
        db      "CCkllllllggggggg"
        db      "CCkllllllggggggg"
        db      "CCkllllllggggggg"
        db      "CCkllllllggggggg"
        db      "CCkllllllggggggg"
        db      "CCkllllllggggggg"
        db      "CCkllllllggggggg"
        db      "CCkllllllggggggg"
        db      "CCkllllllggggggg"
        db      "CCkllllllggggggg"

spr_pipe_br:
        db      "gggggggggggggkCC"
        db      "gggggggggggggkCC"
        db      "gggggggggggggkCC"
        db      "gggggggggggggkCC"
        db      "gggggggggggggkCC"
        db      "gggggggggggggkCC"
        db      "gggggggggggggkCC"
        db      "gggggggggggggkCC"
        db      "gggggggggggggkCC"
        db      "gggggggggggggkCC"
        db      "gggggggggggggkCC"
        db      "gggggggggggggkCC"
        db      "gggggggggggggkCC"
        db      "gggggggggggggkCC"
        db      "gggggggggggggkCC"
        db      "gggggggggggggkCC"

spr_stair:
        db      "wwwwwwwwwwwwwwwe"
        db      "waaaaaaaaaaaaaae"
        db      "waaaaaaaaaaaaaae"
        db      "waaaaaaaaaaaaaae"
        db      "waaaaaaaaaaaaaae"
        db      "waaaaaaaaaaaaaae"
        db      "waaaaaaaaaaaaaae"
        db      "waaaaaaaaaaaaaae"
        db      "waaaaaaaaaaaaaae"
        db      "waaaaaaaaaaaaaae"
        db      "waaaaaaaaaaaaaae"
        db      "waaaaaaaaaaaaaae"
        db      "waaaaaaaaaaaaaae"
        db      "waaaaaaaaaaaaaae"
        db      "waaaaaaaaaaaaaae"
        db      "eeeeeeeeeeeeeeee"

spr_coin:
        db      "................"
        db      "................"
        db      "......qqqq......"
        db      ".....qyyyyq....."
        db      "....qyyyyyyq...."
        db      "....qyyqqyyq...."
        db      "....qyyqqyyq...."
        db      "....qyyqqyyq...."
        db      "....qyyqqyyq...."
        db      "....qyyqqyyq...."
        db      "....qyyqqyyq...."
        db      "....qyyyyyyq...."
        db      ".....qyyyyq....."
        db      "......qqqq......"
        db      "................"
        db      "................"

spr_pole:
        db      ".......ll......."
        db      ".......ll......."
        db      ".......ll......."
        db      ".......ll......."
        db      ".......ll......."
        db      ".......ll......."
        db      ".......ll......."
        db      ".......ll......."
        db      ".......ll......."
        db      ".......ll......."
        db      ".......ll......."
        db      ".......ll......."
        db      ".......ll......."
        db      ".......ll......."
        db      ".......ll......."
        db      ".......ll......."

spr_flag:
        db      "................"
        db      "..............ll"
        db      "............wwll"
        db      "..........wwrrll"
        db      "........wwrrrrll"
        db      "......wwrrrrrrll"
        db      "....wwrrrrrrrrll"
        db      "..wwwwrrrrrrrrll"
        db      "....wwrrrrrrrrll"
        db      "......wwrrrrrrll"
        db      "........wwrrrrll"
        db      "..........wwrrll"
        db      "............wwll"
        db      "..............ll"
        db      "..............ll"
        db      "..............ll"

spr_mushroom:
        db      "................"
        db      "......rrrr......"
        db      "....rrrrrrrr...."
        db      "...rrwwrrrwwrr.."
        db      "..rwwwwrrwwwwrr."
        db      "..rwwwwrrwwwwrr."
        db      "..rrwwrrrrwwrrr."
        db      "..rrrrrrrrrrrrr."
        db      "....wssssssssw.."
        db      "....wskssssksw.."
        db      "....wskssssksw.."
        db      "....wssksskssw.."
        db      "....wssskksssw.."
        db      ".....wssssssw..."
        db      "......wwwwww...."
        db      "................"

spr_goomba:
        db      "................"
        db      ".....pppppp....."
        db      "...pppppppppp..."
        db      "..pkkpppppppkkp."
        db      ".pwwkkppppkkwwp."
        db      ".pwwwkppppkwwwp."
        db      "..ppwwppppwwpp.."
        db      "..pppppppppppp.."
        db      "..ppkkkkkkkkpp.."
        db      "..ppwkkkkkkwpp.."
        db      "...pppppppppp..."
        db      "....pttttttp...."
        db      "....pttttttp...."
        db      "..kkkkkkkkkkkk.."
        db      "..kkkkk..kkkkk.."
        db      "................"

spr_goomba_flat:
        db      "................"
        db      "................"
        db      "................"
        db      "................"
        db      "................"
        db      "................"
        db      "................"
        db      "................"
        db      "................"
        db      "................"
        db      "...pppppppppp..."
        db      "..pwwkppppkwwp.."
        db      "..pppppppppppp.."
        db      "...wwwwwwwwww..."
        db      "..kkkkkkkkkkkk.."
        db      "................"

spr_koopa:
        db      "....yyyyy......."
        db      "...yyyyyyy......"
        db      "..yykwyyyy......"
        db      ".ssyyyyyyyy....."
        db      ".ssykkyyyy......"
        db      "..yyyyyyy......."
        db      "...yyyyyy......."
        db      "....gggggggg...."
        db      "...gllggggllgg.."
        db      "..gglllgglllgg.."
        db      "..ggllggggllgg.."
        db      "..gglllgglllgg.."
        db      "...gggggggggg..."
        db      "...wwwwwwwwww..."
        db      "..kkkk....kkkk.."
        db      "..kkkkk...kkkkk."

spr_shell:
        db      "................"
        db      "................"
        db      "................"
        db      "......gggg......"
        db      "....gggllggg...."
        db      "...gllgggglgg..."
        db      "..gllgggggggll.."
        db      "..glgglllgglgg.."
        db      "..gggglllgggggg."
        db      "..ggglllllggggg."
        db      "..gglgglgggllg.."
        db      "...wwwwwwwwwww.."
        db      "....wwwwwwwww..."
        db      ".....wwwwwww...."
        db      "................"
        db      "................"

spr_mario_stand:
        db      "......rrrrr....."
        db      ".....rrrrrrrrr.."
        db      "....nnnsssssn..."
        db      "...nsnsssksssss."
        db      "...nnssssssssss."
        db      "....sssnnnnnns.."
        db      ".....ssssss....."
        db      "....rrbrrr......"
        db      "...rrrbrrbrrr..."
        db      "..rrrrbbbbrrrr.."
        db      "..ssrbybbybrss.."
        db      "..sssbbbbbbsss.."
        db      "..ss.bbbbbb.ss.."
        db      ".....bbb.bbb...."
        db      "....nnn...nnn..."
        db      "...nnnn...nnnn.."

spr_mario_run:
        db      "......rrrrr....."
        db      ".....rrrrrrrrr.."
        db      "....nnnsssssn..."
        db      "...nsnsssksssss."
        db      "...nnssssssssss."
        db      "....sssnnnnnns.."
        db      ".....ssssss....."
        db      "...rrrbrrrr....."
        db      "..rrrrbrrbrr...."
        db      ".ssrrbbbbbrrss.."
        db      "sssbbybbybbbsss."
        db      "sss.bbbbbbbb.ss."
        db      "....bbbbbbbb...."
        db      "...nnbbb.bbbnn.."
        db      "..nnn.....nnn..."
        db      "..nn.......nn..."

spr_mario_jump:
        db      "......rrrrr..ss."
        db      ".....rrrrrrrrsss"
        db      "....nnnsssssn.ss"
        db      "...nsnsssksssss."
        db      "...nnssssssssss."
        db      "....sssnnnnnns.."
        db      ".....ssssss....."
        db      "..ssrrbrrrrr...."
        db      ".ssrrrbrrbrrr..."
        db      "sssrrrbbbbrrr..."
        db      "ss..brbybbybss.."
        db      "....bbbbbbbbsss."
        db      "...bbbbbbbbbb..."
        db      "..nnbbb..bbbnn.."
        db      ".nnnn.....nnnn.."
        db      ".nnn.......nnn.."

spr_super_head:
        db      "................"
        db      "......rrrrr....."
        db      ".....rrrrrrrrr.."
        db      "....nnnsssssn..."
        db      "...nsnsssksssss."
        db      "...nnssssssssss."
        db      "....sssnnnnnns.."
        db      ".....ssssss....."
        db      "...rrrssssrrr..."
        db      "..rrrrrrrrrrrr.."
        db      "..rrrrbrrbrrrr.."
        db      "..ssrrbrrbrrss.."
        db      "..sssrbbbbrsss.."
        db      "..ssbbybbybbss.."
        db      "...sbbbbbbbbs..."
        db      "....bbbbbbbb...."

spr_super_stand:
        db      "....bbbbbbbb...."
        db      "....bbbbbbbb...."
        db      "....bbbbbbbb...."
        db      "....bbbbbbbb...."
        db      "....bbbbbbbb...."
        db      "....bbbbbbbb...."
        db      "....bbb..bbb...."
        db      "....bbb..bbb...."
        db      "....bbb..bbb...."
        db      "....bbb..bbb...."
        db      "....bbb..bbb...."
        db      "....bbb..bbb...."
        db      "....nnn..nnn...."
        db      "...nnnn..nnnn..."
        db      "..nnnnn..nnnnn.."
        db      "..nnnnn..nnnnn.."

spr_super_run:
        db      "....bbbbbbbb...."
        db      "...bbbbbbbbbb..."
        db      "...bbbbbbbbbb..."
        db      "...bbbbbbbbbb..."
        db      "....bbbbbbbb...."
        db      "....bbbbbbbb...."
        db      "...bbb....bbb..."
        db      "..bbb......bbb.."
        db      "..bbb.......bbb."
        db      ".bbb.........bb."
        db      ".bbb.........nn."
        db      ".nnn........nnn."
        db      "nnnn........nnn."
        db      "nnnnn.......nnnn"
        db      "nnnn.........nn."
        db      "................"

spr_super_jump:
        db      "....bbbbbbbb...."
        db      "...bbbbbbbbbb..."
        db      "..bbbbbbbbbbb..."
        db      "..bbbbbbbbbbb..."
        db      "....bbbbbbbb...."
        db      "....bbbbbbbb...."
        db      "...bbb...bbb...."
        db      "..bbbb....bbb..."
        db      ".bbbb......bbb.."
        db      ".nnnb.......bbb."
        db      "nnnn.........bbb"
        db      "nnn...........nn"
        db      "nn.............n"
        db      "................"
        db      "................"
        db      "................"

art_end:
