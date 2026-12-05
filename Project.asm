bits 16
org 100h

SCREEN_WIDTH equ 320
SCREEN_HEIGHT equ 200
MAP_COLUMNS equ 60
MAP_ROWS equ 12
MAP_SIZE equ MAP_COLUMNS*MAP_ROWS
COLOR_SKY equ 1

KEY_LEFT equ 4Bh
KEY_RIGHT equ 4Dh
KEY_UP equ 48h
KEY_DOWN equ 50h
KEY_SPACE equ 39h
KEY_ENTER equ 1Ch
KEY_ESCAPE equ 01h
KEY_SHIFT equ 2Ah

START_LIVES equ 3
START_TIME equ 300
MAX_LIVES equ 99
MAX_SCORE equ 999999

TILE_SKY equ 0
TILE_GROUND equ 1
TILE_BRICK equ 2
TILE_QUESTION_COIN equ 3
TILE_QUESTION_MUSHROOM equ 4
TILE_EMPTY_BLOCK equ 5
TILE_STAIR equ 10
TILE_PIPE_TOP_LEFT equ 6
TILE_PIPE_TOP_RIGHT equ 7
TILE_PIPE_BODY_LEFT equ 8
TILE_PIPE_BODY_RIGHT equ 9
TILE_COIN equ 11
TILE_FLAG equ 12

; physics, 8.8 fixed point
WALK_ACCEL equ 0040h
FRICTION equ 0100h
WALK_MAX_SPEED equ 0200h
RUN_MAX_SPEED equ 0300h
GRAVITY equ 0080h
JUMP_SPEED equ 0F800h
JUMP_CUTOFF equ 0FB00h
MAX_FALL_SPEED equ 0600h
HERO_MAX_X_FP equ 241664

STATE_TITLE equ 0
STATE_PLAYING equ 1
STATE_PAUSED equ 2
STATE_DYING equ 3
STATE_LIFE_LOST equ 4
STATE_GAME_OVER equ 5
STATE_WIN_SEQUENCE equ 6
STATE_LEVEL_COMPLETE equ 7

KEY_P equ 19h

; ==========================================
; PROGRAM START
; ==========================================
start:
    mov ax,cs
    mov ds,ax
    mov es,ax
    mov ss,ax
    mov sp,program_end+2048
    cld

    mov bx,program_end+2063
    shr bx,4
    mov ah,4Ah
    int 21h
    jc memory_error

    mov bx,4000
    mov ah,48h
    int 21h
    jc memory_error
    mov [framebuffer_segment],ax

    mov ax,13h
    int 10h

    mov al,9
    mov dx,KeyboardISR
    mov di,old_int9
    call HookInt

    mov al,8
    mov dx,TimerISR
    mov di,old_int8
    call HookInt

    call ResetPlayer
    mov byte [game_state],STATE_TITLE


.loop:
.wait:
    mov ax,[timer_ticks]
    cmp ax,[last_ticks]
    je .wait
    mov [last_ticks],ax

    ; Handle ESC only once per key press
    cmp byte [key_states+KEY_ESCAPE],1
    jne .escape_release

    cmp byte [escape_was_down],1
    je .state_check

    mov byte [escape_was_down],1

    cmp byte [game_state],STATE_TITLE
    je QuitGame

    cmp byte [game_state],STATE_PLAYING
    je .return_title

    cmp byte [game_state],STATE_PAUSED
    je .return_title

    jmp .state_check

.escape_release:
    mov byte [escape_was_down],0
    jmp .state_check

.return_title:
    mov byte [game_state],STATE_TITLE
    mov byte [menu_selection],0
    mov byte [menu_key_was_down],0
    mov byte [pause_was_down],0
    jmp .render

.state_check:
    cmp byte [game_state],STATE_TITLE
    je .title

    cmp byte [game_state],STATE_PAUSED
    je .paused

    cmp byte [game_state],STATE_PLAYING
    jne .other

.pause_check:
    cmp byte [key_states+KEY_P],1
    jne .pause_release

    cmp byte [pause_was_down],0
    jne .timer

    mov byte [pause_was_down],1
    mov byte [game_state],STATE_PAUSED
    jmp .render

.pause_release:
    mov byte [pause_was_down],0

.timer:
    inc word [second_ticks]
    cmp word [second_ticks],18
    jb .play

    mov word [second_ticks],0
    cmp word [game_time],0
    je .timeup

    dec word [game_time]
    jnz .play

.timeup:
    call StartDeath
    jmp .render

.play:
    cmp word [invulnerability_ticks],0
    je .physics

    dec word [invulnerability_ticks]

.physics:
    call UpdatePhysics

    cmp byte [game_state],STATE_PLAYING
    jne .render

call UpdateEnemies
call UpdateMushroom

cmp byte [game_state],STATE_PLAYING
jne .render

call CheckFlag
jmp .render

.title:
    call UpdateTitleMenu
    jmp .render

.paused:
    cmp byte [key_states+KEY_P],1
    jne .resume_release

    cmp byte [pause_was_down],0
    jne .render

    mov byte [pause_was_down],1
    mov byte [game_state],STATE_PLAYING
    jmp .render

.resume_release:
    mov byte [pause_was_down],0
    jmp .render

.other:
    call UpdateGameState

.render:
    call RenderFrame
    jmp .loop


QuitGame:
    mov al,8
    mov si,old_int8
    call UnhookInt

    mov al,9
    mov si,old_int9
    call UnhookInt

    mov ax,3
    int 10h

    mov es,[framebuffer_segment]
    mov ah,49h
    int 21h

    mov ax,4C00h
    int 21h

memory_error:
    mov ax,3
    int 10h
    mov dx,memory_error_msg
    mov ah,9
    int 21h
    mov ax,4C01h
    int 21h

; ==========================================
; INTERRUPTS
; ==========================================
; AL = vector, DX = new handler, DI = dword to store the old vector
HookInt:
    push ax
    mov ah,35h
    int 21h
    mov [di],bx
    mov [di+2],es
    pop ax
    mov ah,25h
    int 21h
    push ds
    pop es
    ret

; AL = vector, SI = dword holding the old vector
UnhookInt:
    push ds
    lds dx,[si]
    mov ah,25h
    int 21h
    pop ds
    ret

KeyboardISR:
    push ax
    push bx
    push ds
    push cs
    pop ds

    in al,60h
    mov bl,al
    xor bh,bh

    in al,61h
    mov ah,al
    or al,80h
    out 61h,al
    and ah,7Fh
    mov al,ah
    out 61h,al

    mov al,bl
    cmp al,0E0h
    je .extended_prefix

    mov byte [e0_prefix],0

    shr al,7
    xor al,1
    and bx,7Fh
    mov [key_states+bx],al
    jmp .keyboard_done

.extended_prefix:
    mov byte [e0_prefix],1

.keyboard_done:
    mov al,20h
    out 20h,al

    pop ds
    pop bx
    pop ax
    iret

TimerISR:
    inc word [cs:timer_ticks]
    jmp far [cs:old_int8]

; ==========================================
; RESET
; ==========================================

ResetMap:
    ; Clear original map
    mov di,original_map
    mov cx,MAP_SIZE
    xor ax,ax
    rep stosb

    ; Create ground, leaving two pits
    xor bx,bx

.ground:
    lea ax,[bx-18]
    cmp ax,2
    jbe .next

    lea ax,[bx-37]
    cmp ax,2
    jbe .next

    mov byte [original_map+600+bx],TILE_GROUND
    mov byte [original_map+660+bx],TILE_GROUND

.next:
    inc bx
    cmp bx,MAP_COLUMNS
    jb .ground

    ; Add all map objects
    mov si,map_data

.tile:
    lodsb
    test al,al
    jz .copy_map

    mov dl,al

.index:
    lodsw
    test ax,ax
    jz .tile

    mov bx,ax
    mov [original_map+bx],dl
    jmp .index

.copy_map:
    ; Restore working map from original map
    mov si,original_map
    mov di,level_map
    mov cx,MAP_SIZE
    rep movsb

    ret


ResetEnemies:
    mov si,enemy_init
    mov di,enemy_x
    mov cx,24
    rep movsw

    mov di,enemy_grace
    mov cx,16
    xor ax,ax
    rep stosb

    mov di,enemy_y
    mov cx,8
    mov ax,144
    rep stosw

    mov di,enemy_vy
    mov cx,8
    xor ax,ax
    rep stosw

    ret

ResetPlayer:
    call ResetMap
    call ResetEnemies
    xor ax,ax
    mov di,zero_start
    mov cx,zero_end-zero_start
    rep stosb
    mov word [hero_x],32
mov word [hero_y],136
mov word [hero_previous_y],136
mov dword [hero_x_fp],8192
mov word [hero_y_fp],34816
    mov byte [hero_on_ground],1
    mov byte [hero_hp],1
    mov word [invulnerability_ticks],0
    ret

; ==========================================
; ENEMIES
; ==========================================
UpdateEnemies:
    xor bx,bx                       ; BX = enemy index * 2
.loop:
    cmp byte [enemy_grace+bx],0
    je .state_check
    dec byte [enemy_grace+bx]

.state_check:
    mov ax,[enemy_state+bx]

    cmp ax,3
    je .next

    cmp ax,5
    jne .flattened_check

    ; Activate when within one tile of visible screen
    mov ax,[enemy_x+bx]
    add ax,16
    cmp ax,[camera_x]
    jb .next

    mov ax,[camera_x]
    add ax,336
    cmp [enemy_x+bx],ax
    ja .next

    mov word [enemy_state+bx],0
    jmp .normal_state

.flattened_check:
    cmp ax,4
    jne .normal_state

    cmp byte [enemy_grace+bx],0
    jne .next

    mov word [enemy_state+bx],3
    jmp .next

.normal_state:
    ; Stationary shells do not move
    cmp word [enemy_state+bx],1
    je .collide

    mov si,[enemy_x+bx]
    mov cx,[enemy_dir+bx]

    ; Sliding shell moves 3 pixels
    cmp word [enemy_state+bx],2
    jne .walking

    test cx,cx
    js .shell_left
    add si,3
    jmp .wall_probe

.shell_left:
    sub si,3
    jmp .wall_probe

.walking:
    add si,cx

.wall_probe:
    ; Check wall in front
    mov ax,si
    test cx,cx
    js .left_probe
    add ax,15
    jmp .check_wall

.left_probe:
    dec ax

.check_wall:
    mov dx,[enemy_y+bx]
    add dx,8
    call CheckSolid
    test al,al
    jz .wall_clear

    ; Stop a sliding shell when it hits a wall
    cmp word [enemy_state+bx],2
    je .stop_shell

    ; Normal enemies turn around
    jmp .turn

.stop_shell:
    neg word [enemy_dir+bx]
    jmp .collide

.wall_clear:
    ; Check collision with other active enemies
    xor di,di

.enemy_check:
    cmp di,bx
    je .enemy_next

    cmp word [enemy_state+di],3
    je .enemy_next

    cmp word [enemy_state+di],5
    je .enemy_next

    mov ax,si
    add ax,16
    cmp ax,[enemy_x+di]
    jbe .enemy_next

    mov ax,[enemy_x+di]
    add ax,16
    cmp ax,si
    jbe .enemy_next

    ; Sliding shells pass through enemies
    cmp word [enemy_state+bx],2
    je .enemy_next

    jmp .turn

.enemy_next:
    add di,2
    cmp di,16
    jb .enemy_check

    ; All walking enemies turn at platform edges
    cmp word [enemy_state+bx],2
    je .move

    mov ax,si
    test cx,cx
    js .left_edge
    add ax,8
    jmp .check_edge

.left_edge:
    dec ax

.check_edge:
    mov dx,[enemy_y+bx]
    add dx,16
    call CheckSolid
    test al,al
    jz .turn


.move:
    cmp si,928
    jbe .min
    mov si,928

.min:
    cmp si,32
    jae .store
    mov si,32

.store:
    mov [enemy_x+bx],si
    jmp .gravity

.turn:
    neg word [enemy_dir+bx]
    jmp .collide

.gravity:
    ; Apply gravity to enemies
    mov ax,[enemy_vy+bx]
    add ax,0080h
    cmp ax,0400h
    jbe .fall_speed
    mov ax,0400h

.fall_speed:
    mov [enemy_vy+bx],ax
    shr ax,8
    add [enemy_y+bx],ax

    ; Check ground below the enemy
    mov ax,[enemy_x+bx]
    add ax,8
    mov dx,[enemy_y+bx]
    add dx,16
    call CheckSolid
    test al,al
    jz .fall_check

    mov dx,[enemy_y+bx]
    add dx,16
    and dx,0FFF0h
    sub dx,16
    mov [enemy_y+bx],dx
    mov word [enemy_vy+bx],0

.fall_check:
    cmp word [enemy_y+bx],192
    jb .enemy_alive
    mov word [enemy_state+bx],3
    jmp .next

.enemy_alive:
    cmp word [enemy_state+bx],2
    jne .collide

    call CheckShellHits

.collide:
    ; Check horizontal overlap
    mov ax,[hero_x]
    add ax,16
    cmp ax,[enemy_x+bx]
    jbe .next

    mov ax,[enemy_x+bx]
    add ax,16
    cmp ax,[hero_x]
    jbe .next

    mov ax,[hero_y]
    add ax,24
    cmp ax,[enemy_y+bx]
    jbe .next

    mov ax,[enemy_y+bx]
    add ax,16
    cmp [hero_y],ax
    jae .next

    ; Stationary shell
    cmp word [enemy_state+bx],1
    jne .check_sliding

    cmp byte [enemy_grace+bx],0
    jne .next

    jmp .kick

.check_sliding:
    cmp word [enemy_state+bx],2
    jne .check_stomp

    ; Ignore the shell briefly after Mario kicks it
    cmp byte [enemy_grace+bx],0
    jne .next

.check_stomp:
    ; Mario must be falling, not rising
    mov ax,[hero_y]
    cmp ax,[hero_previous_y]
    jb .next

    ; Previous feet must be at or above enemy top
    mov ax,[hero_previous_y]
    add ax,24
    cmp ax,[enemy_y+bx]
    ja .side_hit

    ; Stomping a sliding shell stops it
    cmp word [enemy_state+bx],2
    je .shell

    ; Goomba
    cmp word [enemy_type+bx],0
    jne .koopa

    mov word [enemy_state+bx],4
mov byte [enemy_grace+bx],18
mov ax,100
jmp .stomp_score

.koopa:
    ; Turn Koopa into stationary shell
    mov word [enemy_state+bx],1
    mov byte [enemy_grace+bx],8
    mov ax,400
    jmp .stomp_score

.stomp_score:
    mov cl,[stomp_chain]
    cmp cl,4
    jbe .chain_shift
    mov cl,4

.chain_shift:
    shl ax,cl
    movzx eax,ax
    add dword [score],eax
    call CapScore

    cmp byte [stomp_chain],4
    jae .bounce
    inc byte [stomp_chain]
    jmp .bounce

.shell:
    mov word [enemy_state+bx],1
    mov byte [enemy_grace+bx],8
    mov byte [stomp_chain],0

.bounce:
    mov word [hero_y],128
    call SaveHeroY
    mov word [hero_vy],JUMP_SPEED
    mov byte [hero_on_ground],0
    mov byte [air_jumps],0
    jmp .next

.side_hit:
    cmp word [invulnerability_ticks],0
    jne .next

    mov byte [stomp_chain],0

    cmp byte [hero_hp],2
    jne .die

    mov byte [hero_hp],1
    mov word [invulnerability_ticks],36
    jmp .done

.die:
    call StartDeath
    jmp .done
.kick:
    mov word [enemy_state+bx],2
    mov byte [enemy_grace+bx],8
    mov word [enemy_dir+bx],1
    mov ax,[hero_x]
    cmp ax,[enemy_x+bx]
    jb .kick_score
    mov word [enemy_dir+bx],-1

.kick_score:
    ; Award 400 points for kicking the shell
    add dword [score],400
    call CapScore
    jmp .next
.next:
    add bx,2
    cmp bx,16
    jb .loop
.done:
    ret

; Check whether a sliding shell hits another enemy
CheckShellHits:
    pusha

    xor di,di

.loop:
    ; Do not compare shell against itself
    cmp di,bx
    je .next

    ; Only walking enemies can be defeated
    cmp word [enemy_state+di],0
    jne .next

    ; Horizontal collision
    mov ax,[enemy_x+bx]
    add ax,16
    cmp ax,[enemy_x+di]
    jbe .next

    mov ax,[enemy_x+di]
    add ax,16
    cmp ax,[enemy_x+bx]
    jbe .next

    ; Defeat enemy
    mov word [enemy_state+di],3
    mov byte [enemy_grace+di],0

    ; Award 500 points
    add dword [score],500
    call CapScore

.next:
    add di,2
    cmp di,16
    jb .loop

    popa
    ret
; ==========================================
; DRAWING
; ==========================================
; Fill rectangle. DI = x (signed), BX = y, CX = width, DX = height, AL = colour
FillRect:
    pusha
    push es
    mov si,cx
    test di,di
    jns .right
    neg di
    sub si,di
    jbe .done
    xor di,di
    jmp .height
.right:
    mov cx,SCREEN_WIDTH
    sub cx,di
    jbe .done
    cmp si,cx
    jbe .height
    mov si,cx
.height:
    mov cx,SCREEN_HEIGHT
    sub cx,bx
    jbe .done
    cmp dx,cx
    jbe .go
    mov dx,cx
.go:
    mov es,[framebuffer_segment]
    imul bx,bx,SCREEN_WIDTH
    add bx,di
.row:
    mov di,bx
    mov cx,si
    rep stosb
    add bx,SCREEN_WIDTH
    dec dx
    jnz .row
.done:
    pop es
    popa
    ret

; Draw a list of rectangles (dx,dy,w,h,colour ... 0FFh) at DI = x, BX = y. SI = list
DrawShape:
    pusha
    mov bp,sp                       ; [bp] = x, [bp+8] = y
.next:
    cmp byte [si],0FFh
    je .done
    movzx di,byte [si]
    add di,[bp]
    movzx bx,byte [si+1]
    add bx,[bp+8]
    movzx cx,byte [si+2]
    movzx dx,byte [si+3]
    mov al,[si+4]
    call FillRect
    add si,5
    jmp .next
.done:
    popa
    ret

; DI = x, BX = y, DL = tile
DrawTile:
    push si
    movzx si,dl
    add si,si
    mov si,[tile_shapes+si]
    test si,si
    jz .done
    call DrawShape
.done:
    pop si
    ret

    ; Draw the complete level map
DrawMap:
    pusha

    xor si,si
    mov bp,MAP_ROWS
    xor bx,bx

.row:
    mov di,[camera_x]
    neg di
    mov cx,MAP_COLUMNS

.col:
    mov dl,[level_map+si]
    call DrawTile

    inc si
    add di,16
    loop .col

    add bx,16
    dec bp
    jnz .row

    popa
    ret

; Draw 8x8 sprite at 2x scale. SI = sprite, DI = x, BX = y, AH = colour used for colour 4
; Draw 8x8 enemy sprites or 8x16 Mario sprite at 2x scale
; SI = sprite, DI = x, BX = y, AH = colour used for colour 4
DrawSprite:
    pusha

   cmp si,mario_sprite
jne .small_sprite
mov bp,96
jmp .cell

.small_sprite:
    mov bp,64

.cell:
    lodsb
    test al,al
    jz .skip

    cmp al,4
    jne .draw
    mov al,ah

.draw:
    mov cx,2
    mov dx,cx
    call FillRect

.skip:
    add di,2
    dec bp
    test bp,7
    jnz .cell

    sub di,16
add bx,2
test bp,bp
jnz .cell

    popa
    ret

DrawEnemies:
    xor bp,bp

.loop:
    ; Skip defeated and inactive enemies
    cmp word [enemy_state+bp],3
    je .next

    cmp word [enemy_state+bp],5
    je .next

    ; Skip enemies completely left of screen
    mov ax,[enemy_x+bp]
    add ax,16
    cmp ax,[camera_x]
    jb .next

    ; Skip enemies completely right of screen
    mov ax,[camera_x]
    add ax,320
    cmp [enemy_x+bp],ax
    jae .next

    ; Calculate screen position
    mov di,[enemy_x+bp]
    sub di,[camera_x]

    ; Draw flattened Goomba
    cmp word [enemy_state+bp],4
    je .flat

    ; Select enemy sprite
    mov si,goomba_sprite

    cmp word [enemy_type+bp],0
    je .draw

    mov si,koopa_sprite

    cmp word [enemy_state+bp],0
    je .draw

    mov si,koopa_shell_sprite
    jmp .draw

.flat:
    mov bx,[enemy_y+bp]
    add bx,12
    mov si,goomba_flat_shape
    call DrawShape
    jmp .next

.draw:
    mov bx,[enemy_y+bp]
    mov ah,4
    call DrawSprite

.next:
    add bp,2
    cmp bp,16
    jb .loop

    ret

DrawMushroom:
    cmp byte [mushroom_active],1
    jne .done
    mov di,[mushroom_x]
    sub di,[camera_x]
    mov bx,[mushroom_y]
    mov si,mushroom_shape
    jmp DrawShape
.done:
    ret

; ==========================================
; PRINTING (BIOS teletype)
; ==========================================
; DX = row:col, SI = zero-terminated string
PrintAt:
    mov ah,2
    xor bh,bh
    int 10h
PrintStr:
    lodsb
    test al,al
    jz .done
    mov ah,0Eh
    mov bx,15
    int 10h
    jmp PrintStr
.done:
    ret

; EAX = number
; EAX = number
PrintNumber:
    xor cx,cx
    jmp PrintFixedNumber

; EAX = number, CL = required number of digits
PrintFixedNumber:
    push bp
    movzx bp,cl
    mov ebx,10
    xor cx,cx

.divide:
    xor edx,edx
    div ebx
    push dx
    inc cx
    test eax,eax
    jnz .divide

.pad:
    cmp cx,bp
    jae .print
    push word 0
    inc cx
    jmp .pad

.print:
    pop ax
    add al,'0'
    mov ah,0Eh
    mov bx,15
    int 10h
    loop .print

    pop bp
    ret

DrawHUD:
    ; Score - 6 digits
    mov dx,0000h
    mov si,hud_score
    call PrintAt
    mov eax,[score]
    mov cl,6
    call PrintFixedNumber

    ; Coins - 2 digits
    mov dx,0010h
    mov si,hud_coins
    call PrintAt
    movzx eax,word [coins]
    mov cl,2
    call PrintFixedNumber

    ; World
    mov dx,001Ch
    mov si,hud_world
    call PrintAt

    ; Lives
    mov dx,0100h
    mov si,hud_lives
    call PrintAt
    movzx eax,byte [lives]
    mov cl,2
    call PrintFixedNumber

    ; Time - 3 digits
    mov dx,010Ch
    mov si,hud_time
    call PrintAt
    movzx eax,word [game_time]
    mov cl,3
    call PrintFixedNumber

    ; Health
    mov dx,0118h
    mov si,hud_health
    call PrintAt

    mov si,hud_small
    cmp byte [hero_hp],2
    jne .health
    mov si,hud_super

.health:
    call PrintStr
    ret

RenderFrame:
    mov es,[framebuffer_segment]    ; clear to sky
    xor di,di
    mov ax,COLOR_SKY*101h
    mov cx,32000
    rep stosw
    push ds
    pop es

    mov ax,[hero_x]                 ; camera follows Mario, 0..640
    sub ax,160
    jnc .cam_max
    xor ax,ax
.cam_max:
    cmp ax,640
    jbe .cam_check
    mov ax,640

.cam_check:
    cmp ax,[camera_x]
    jae .cam_set
    mov ax,[camera_x]

.cam_set:
    mov [camera_x],ax

    call DrawMap
    call DrawEnemies
    call DrawMushroom

    cmp byte [game_state],STATE_DYING
    je .draw_hero

    cmp byte [game_state],STATE_LIFE_LOST
    je .panel

    cmp byte [game_state],STATE_GAME_OVER
    je .panel

    cmp byte [game_state],STATE_LEVEL_COMPLETE
    je .panel

    ; Blink Mario while invulnerable
    cmp word [invulnerability_ticks],0
    je .draw_hero

    test byte [timer_ticks],1
    jnz .present

.draw_hero:
.show_hero:
    mov di,[hero_x]
    sub di,[camera_x]
    mov bx,[hero_y]
    mov si,mario_sprite
    mov ah,[hero_hp]                ; hp 1 -> colour 4, hp 2 -> colour 12
    shl ah,3
    sub ah,4
    call DrawSprite
    jmp .present
.panel:
    mov di,40
    mov bx,70
    mov cx,240
    mov dx,60
    mov al,6
    call FillRect

.present:
    push ds
    mov ds,[framebuffer_segment]
    mov ax,0A000h
    mov es,ax
    xor si,si
    xor di,di
    mov cx,32000
    rep movsw
    pop ds
    push ds
    pop es

cmp byte [game_state],STATE_PLAYING
je DrawHUD

cmp byte [game_state],STATE_LEVEL_COMPLETE
je .level_complete

cmp byte [game_state],STATE_TITLE
je .title

cmp byte [game_state],STATE_PAUSED
je .pause

mov si,life_lost_msg
cmp byte [game_state],STATE_LIFE_LOST
je .message

mov si,game_over_msg
cmp byte [game_state],STATE_GAME_OVER
jne .done
.message:
mov dx,0C0Ah
jmp PrintAt

.title:
    mov dx,080Ah
    mov si,title_msg
    call PrintAt

    ; Draw START GAME
    mov dx,0A0Ah
    mov si,start_msg
    call PrintAt

    ; Draw EXIT
    mov dx,0C0Ah
    mov si,exit_msg
    call PrintAt

    ; Highlight selected option
    cmp byte [menu_selection],0
    jne .select_exit

    mov dx,0A08h
    mov si,selected_marker
    call PrintAt
    jmp .menu_help

.select_exit:
    mov dx,0C08h
    mov si,selected_marker
    call PrintAt

.menu_help:
    mov dx,0E05h
    mov si,menu_help_msg
    call PrintAt
    jmp .done

.level_complete:
    mov dx,080Ah
    mov si,level_complete_msg
    call PrintAt

    mov dx,0A08h
    mov si,hud_score
    call PrintAt
    mov eax,[score]
    call PrintNumber

    mov dx,0C08h
    mov si,hud_coins
    call PrintAt
    movzx eax,word [coins]
    call PrintNumber

    mov dx,0E08h
    mov si,hud_time
    call PrintAt
    movzx eax,word [game_time]
    call PrintNumber

    mov dx,1005h
    mov si,level_complete_help
    call PrintAt
    jmp .done

.pause:
mov dx,0A0Ah
mov si,pause_msg
call PrintAt
jmp .done
.done:
    ret

; ==========================================
; TILES
; ==========================================
; AX = x, DX = y  ->  AL = tile, SI = map index (AH clobbered)
GetTile:
    cmp ax,960
    jae .outside
    cmp dx,192
    jae .outside
    mov si,dx
    shr si,4
    imul si,si,MAP_COLUMNS
    shr ax,4
    add si,ax
    mov al,[level_map+si]
    ret
.outside:
    xor al,al
    ret

; AX = x, DX = y  ->  AL = 1 if solid (sky, coin and flag are not). Keeps all other registers
; AX = x, DX = y -> AL = 1 if solid
CheckSolid:
    push si
    call GetTile
    pop si

    cmp al,TILE_SKY
    je .not_solid

    cmp al,TILE_COIN
    je .not_solid

    cmp al,TILE_FLAG
    je .not_solid

    mov al,1
    ret

.not_solid:
    xor al,al
    ret
; CX = fixed offset; probes three points of Mario's box (offsets 1, 8, 15 on the other axis).
; HeroSide: CX is an X offset.  HeroVert: CX is a Y offset.  ZF clear = something solid
HeroSide:
    xor bx,bx
    jmp HeroProbe
HeroVert:
    mov bx,1
HeroProbe:
    push si
    mov si,probes
.next:
    movzx ax,byte [si]
    mov dx,cx
    test bx,bx
    jnz .go
    xchg ax,dx
.go:
    add ax,[hero_x]
    add dx,[hero_y]
    call CheckSolid
    test al,al
    jnz .done
    inc si
    cmp si,probes+3
    jb .next
    xor al,al
.done:
    pop si
    ret

SaveHeroY:
    mov ax,[hero_y]
    shl ax,8
    mov [hero_y_fp],ax
    ret

; ==========================================
; PHYSICS
; ==========================================
UpdatePhysics:
    pusha
    mov ax,[hero_y]
    mov [hero_previous_y],ax

    mov bx,WALK_MAX_SPEED
    cmp byte [key_states+KEY_SHIFT],1
    jne .accel
    mov bx,RUN_MAX_SPEED
.accel:
    mov ax,[hero_vx]
    cmp byte [key_states+KEY_LEFT],1
    jne .check_right
    sub ax,WALK_ACCEL
    neg bx
    cmp ax,bx
    jge .store_vx
    mov ax,bx
    jmp .store_vx
.check_right:
    cmp byte [key_states+KEY_RIGHT],1
    jne .friction
    add ax,WALK_ACCEL
    cmp ax,bx
    jle .store_vx
    mov ax,bx
    jmp .store_vx
.friction:
    test ax,ax
    jz .store_vx
    mov cx,FRICTION
    jg .slow
    neg cx
.slow:
    mov dx,ax
    sub ax,cx
    xor dx,ax                       ; sign changed = crossed zero
    jns .store_vx
    xor ax,ax
.store_vx:
    mov [hero_vx],ax

    movsx eax,ax                    ; move horizontally, clamp to level
    add eax,[hero_x_fp]
    jns .max
    xor eax,eax
.max:
    cmp eax,HERO_MAX_X_FP
    jbe .set_x
    mov eax,HERO_MAX_X_FP
.set_x:
    mov ebx,[camera_x]
    shl ebx,8
    cmp eax,ebx
    jae .check_right_limit
    mov eax,ebx

.check_right_limit:
    mov ebx,[camera_x]
    add ebx,304
    shl ebx,8
    cmp eax,ebx
    jbe .store_position
    mov eax,ebx

.store_position:
    mov [hero_x_fp],eax
    shr eax,8
    mov [hero_x],ax

    mov cx,[hero_vx]                ; side collision
    test cx,cx
    jz .ground
    jg .right
    xor cx,cx
    call HeroSide
    jz .ground
    mov ax,[hero_x]
    and ax,0FFF0h
    add ax,16
    jmp .push_out
.right:
    mov cx,15
    call HeroSide
    jz .ground
    mov ax,[hero_x]
    add ax,15
    and ax,0FFF0h
    sub ax,16
.push_out:
    mov [hero_x],ax
    mov word [hero_vx],0
    movzx eax,ax
    shl eax,8
    mov [hero_x_fp],eax

.ground:                            ; still standing on something?
    cmp byte [hero_on_ground],1
    jne .jump_input
    mov cx,24
    call HeroVert
    jnz .jump_input
    mov byte [hero_on_ground],0

.jump_input:
    cmp byte [key_states+KEY_SPACE],1
    jne .release
    cmp byte [jump_was_down],1
    je .vertical
    mov byte [jump_was_down],1
    cmp byte [hero_on_ground],1
    jne .vertical
    mov byte [hero_on_ground],0
    mov byte [air_jumps],0

.jump:
    mov word [hero_vy],JUMP_SPEED
    jmp .vertical
.release:                           ; releasing Space cuts the jump short
    xor al,al
    xchg al,[jump_was_down]
    test al,al
    jz .vertical
    cmp word [hero_vy],JUMP_CUTOFF
    jge .vertical
    mov word [hero_vy],JUMP_CUTOFF

.vertical:
    cmp byte [hero_on_ground],1
    je .end
    mov ax,[hero_vy]
    add ax,GRAVITY
    cmp ax,MAX_FALL_SPEED
    jle .set_vy
    mov ax,MAX_FALL_SPEED
.set_vy:
    mov [hero_vy],ax
    add ax,[hero_y_fp]
    mov [hero_y_fp],ax
    shr ax,8
    mov [hero_y],ax
    cmp ax,200
    jbe .direction
    cmp word [hero_vy],0
    jge .pit_death
    xor ax,ax                       ; went above the top
    mov [hero_y],ax
    mov [hero_y_fp],ax
    mov [hero_vy],ax
.direction:
    cmp word [hero_vy],0
    jl .head
    mov cx,24                  ; falling: feet
call HeroVert
jz .pit
mov ax,[hero_y]
add ax,24
and ax,0FFF0h
sub ax,24
    mov [hero_y],ax
    call SaveHeroY
    mov word [hero_vy],0
    mov byte [hero_on_ground],1
    mov byte [air_jumps],0
    mov byte [stomp_chain],0
    jmp .end
.head:                              ; rising: head
    xor cx,cx
    call HeroVert
    jz .pit
    mov ax,[hero_x]
    add ax,8
    mov dx,[hero_y]
    call ActivateBlock
    mov ax,[hero_y]
    and ax,0FFF0h
    add ax,16
    mov [hero_y],ax
    call SaveHeroY
    mov word [hero_vy],0
.pit:
    cmp word [hero_y],176
    jb .end
.pit_death:
    call StartDeath
.end:
    call CollectCoins
    popa
    ret

; ==========================================
; COINS, BLOCKS, MUSHROOM
; ==========================================
CollectCoins:
    cmp byte [game_state],STATE_PLAYING
    jne .done
    mov ax,[hero_x]
    add ax,8
    mov dx,[hero_y]
    add dx,8
    call GetTile
    cmp al,TILE_COIN
    jne .done
    mov byte [level_map+si],TILE_SKY
    jmp AddCoin
.done:
    ret

CapScore:
    cmp dword [score],MAX_SCORE
    jbe .done
    mov dword [score],MAX_SCORE
.done:
    ret

AddCoin:
    inc word [coins]
    add dword [score],200
    
    call CapScore
    cmp word [coins],100            ; 100 coins = extra life
    jb .done
    mov word [coins],0
    cmp byte [lives],MAX_LIVES
    jae .done
    inc byte [lives]
.done:
    ret

; AX = x, DX = y of the point that hit the block (clobbers AX, BX, DX, SI)
ActivateBlock:
    mov bx,ax
    call GetTile
    cmp al,TILE_QUESTION_COIN
    je .coin
    cmp al,TILE_QUESTION_MUSHROOM
    je .mushroom
    cmp al,TILE_BRICK
    jne .done
    cmp byte [hero_hp],2            ; only Super Mario breaks bricks
    jne .done
    mov byte [level_map+si],TILE_SKY
    add dword [score],50
    jmp CapScore
.coin:
    mov byte [level_map+si],TILE_EMPTY_BLOCK
    jmp AddCoin
.mushroom:
    mov byte [level_map+si],TILE_EMPTY_BLOCK
    and bx,0FFF0h
    add bx,2
    mov [mushroom_x],bx
    and dx,0FFF0h
    sub dx,12
    mov [mushroom_y],dx
    mov dword [mushroom_dir],1      ; dir = 1, vy = 0
    mov byte [mushroom_active],1
.done:
    ret

UpdateMushroom:
    cmp byte [mushroom_active],1
    jne .done
    mov cx,[mushroom_dir]           ; +1 / -1
    mov dx,[mushroom_y]
    add dx,6
    mov ax,[mushroom_x]
    dec ax                          ; probe x-1 going left
    test cx,cx
    jl .probe
    add ax,13                       ; probe x+12 going right
.probe:
    call CheckSolid
    test al,al
    jz .walk
    neg word [mushroom_dir]
    jmp .gravity
.walk:
    add [mushroom_x],cx

.gravity:
    mov ax,[mushroom_vy]
    inc ax
    cmp ax,3
    jbe .fall
    mov ax,3
.fall:
    mov [mushroom_vy],ax
    add [mushroom_y],ax

    mov dx,[mushroom_y]
    add dx,12
    mov ax,[mushroom_x]
    add ax,2
    call CheckSolid
    test al,al
    jnz .land
    mov ax,[mushroom_x]
    add ax,10
    call CheckSolid
    test al,al
    jz .check
.land:
    and dx,0FFF0h
    sub dx,12
    mov [mushroom_y],dx
    mov word [mushroom_vy],0

.check:
    cmp word [mushroom_y],192       ; fell out of the level
    jae .remove
    mov ax,[mushroom_x]             ; touching Mario?
    add ax,12
    cmp ax,[hero_x]
    jbe .done
    mov ax,[hero_x]
    add ax,16
    cmp ax,[mushroom_x]
    jbe .done
    mov ax,[mushroom_y]
    add ax,12
    cmp ax,[hero_y]
    jbe .done
   mov ax,[hero_y]
add ax,24
cmp ax,[mushroom_y]
    jbe .done
    mov byte [hero_hp],2
    add dword [score],1000
    call CapScore
.remove:
    mov byte [mushroom_active],0
.done:
    ret

; ==========================================
; TITLE MENU
; ==========================================
UpdateTitleMenu:

    ; Up and Down selection
    cmp byte [menu_key_was_down],0
    jne .release_check

    cmp byte [key_states+KEY_UP],1
    jne .check_down

    mov byte [menu_selection],0
    mov byte [menu_key_was_down],1
    jmp .enter_check

.check_down:
    cmp byte [key_states+KEY_DOWN],1
    jne .enter_check

    mov byte [menu_selection],1
    mov byte [menu_key_was_down],1
    jmp .enter_check

.release_check:
    cmp byte [key_states+KEY_UP],1
    je .enter_check

    cmp byte [key_states+KEY_DOWN],1
    je .enter_check

    mov byte [menu_key_was_down],0

.enter_check:
    cmp byte [key_states+KEY_ENTER],1
    jne .done

    cmp byte [menu_selection],1
    je .exit

    ; Start a new game
    mov byte [game_state],STATE_PLAYING
    mov byte [menu_selection],0
    mov byte [pause_was_down],0

    mov word [game_time],START_TIME
    mov word [second_ticks],0
    mov word [state_ticks],0

    mov byte [lives],START_LIVES
    mov word [coins],0
    mov dword [score],0

    call ResetPlayer
    jmp .done

.exit:
    jmp QuitGame

.done:
    ret


; ==========================================
; GAME STATES
; ==========================================

CheckFlag:
    cmp word [hero_x],928
    jbe .done

    cmp word [hero_y],144
    jae .done

    mov ax,[hero_y]
add ax,24
shr ax,4

    cmp ax,3
    jbe .top
    cmp ax,4
    je .row4
    cmp ax,5
    je .row5
    cmp ax,7
    jbe .row6
    mov eax,100
    jmp .award

.top:
    mov eax,5000
    jmp .award

.row4:
    mov eax,2000
    jmp .award

.row5:
    mov eax,800
    jmp .award

.row6:
    mov eax,400

.award:
    add dword [score],eax
    call CapScore

mov word [hero_x],928
mov dword [hero_x_fp],237568
    mov word [hero_vx],0
    mov word [hero_vy],0

    mov byte [game_state],STATE_WIN_SEQUENCE
    mov byte [win_phase],0
    mov word [state_ticks],0

.done:
    ret

StartDeath:
    cmp byte [game_state],STATE_PLAYING
    jne .done
    mov byte [game_state],STATE_DYING
    mov word [state_ticks],0
    mov word [hero_vx],0
    mov word [hero_vy],0FD00h
    mov byte [hero_on_ground],0
.done:
    ret

UpdateGameState:
    mov al,[game_state]

    cmp al,STATE_DYING
    je .dying

    cmp al,STATE_LIFE_LOST
    je .life_lost

    cmp al,STATE_GAME_OVER
    je .game_over

    cmp al,STATE_WIN_SEQUENCE
    je .win_sequence

    cmp al,STATE_LEVEL_COMPLETE
    je .level_complete

    ret

.dying:
    inc word [state_ticks]

    mov ax,[hero_vy]
    add [hero_y_fp],ax
    add word [hero_vy],GRAVITY

    mov ax,[hero_y_fp]
    shr ax,8
    mov [hero_y],ax

    cmp word [state_ticks],27
    jb .done

    dec byte [lives]

    cmp byte [lives],0
    je .over

    mov byte [game_state],STATE_LIFE_LOST
    mov word [state_ticks],0
    ret

.over:
    mov byte [game_state],STATE_GAME_OVER
    mov word [state_ticks],0
    ret

.life_lost:
    inc word [state_ticks]
    cmp word [state_ticks],36
    jb .done

    ; Reset the level after losing a life
    mov word [game_time],START_TIME
    mov word [second_ticks],0
    mov word [state_ticks],0

    call ResetPlayer

    mov byte [game_state],STATE_PLAYING
    ret

.win_sequence:
    inc word [state_ticks]

    cmp byte [win_phase],0
    jne .win_walk

    ; Slide Mario down to the flagpole base
    cmp word [hero_y],136
    jae .win_check

    add word [hero_y],2
    cmp word [hero_y],136
    jb .win_check

    mov word [hero_y],136

.win_check:
    cmp word [state_ticks],18
    jb .done

    mov byte [win_phase],1
    mov word [state_ticks],0
    ret

.win_walk:
    add word [hero_x],2
    add dword [hero_x_fp],512

    cmp word [state_ticks],18
    jb .done

    movzx eax,word [game_time]
    imul eax,50
    add dword [score],eax
    call CapScore

    mov byte [game_state],STATE_LEVEL_COMPLETE
    mov word [state_ticks],0
    ret

.level_complete:
    cmp byte [key_states+KEY_ENTER],1
    jne .done

    mov byte [key_states+KEY_ENTER],0
    mov byte [game_state],STATE_TITLE
    mov byte [menu_selection],0
    mov byte [menu_key_was_down],0
    ret


.game_over:
    cmp byte [key_states+KEY_ENTER],1
    jne .done

    mov byte [lives],START_LIVES
    mov dword [score],0
    mov word [coins],0
    mov word [game_time],START_TIME
    mov word [second_ticks],0
    mov word [state_ticks],0

    call ResetPlayer

    mov byte [game_state],STATE_TITLE

.done:
    ret

; ==========================================
; DATA
; ==========================================
memory_error_msg db 'Not enough memory for framebuffer.$'
title_msg db 'MARIO GAME',0
start_msg db 'START GAME',0
exit_msg db 'EXIT',0
selected_marker db '>',0
menu_help_msg db 'UP/DOWN SELECT - ENTER',0
pause_msg db 'PAUSED - P TO RESUME',0
hud_score db ' SCORE: ',0
hud_coins db '  COINS: ',0
hud_lives db '  LIVES: ',0
hud_time db '  TIME: ',0
hud_world db ' WORLD 1-1',0
hud_health db '  HEALTH: ',0
hud_small db 3,'-',0
hud_super db 3,3,0
life_lost_msg db 'LIFE LOST - RESTARTING',0
game_over_msg db 'GAME OVER - PRESS ENTER',0
level_complete_msg db 'LEVEL COMPLETE!',0
level_complete_help db 'PRESS ENTER TO RETURN',0

probes db 1,8,15

; level: tile code, then map indices (row*60+col), 0-terminated; 0 ends the table
map_data:
    db TILE_QUESTION_COIN
    dw 433,438,443,0
    db TILE_QUESTION_MUSHROOM
    dw 428,447,0
    db TILE_BRICK
    dw 429,430,431,448,449,450,0
    db TILE_COIN
    dw 364,365,366,376,377,390,391,404,405,406,0
    db TILE_PIPE_TOP_LEFT
    dw 502,463,0
    db TILE_PIPE_TOP_RIGHT
    dw 503,464,0
    db TILE_PIPE_BODY_LEFT
    dw 562,523,583,0
    db TILE_PIPE_BODY_RIGHT
    dw 563,524,584,0
db TILE_STAIR
dw 590,531,591,472,532,592,413,473,533,593,599,0

db TILE_FLAG
dw 179,239,299,359,419,479,539,0
db 0

; tile shapes: (dx,dy,w,h,colour)... 0FFh
tile_shapes dw 0,sh_ground,sh_brick,sh_qcoin,sh_qmush,sh_empty,sh_pipe,sh_pipe,sh_pipe,sh_pipe,sh_ground,sh_coin,sh_flag
sh_ground db 0,0,16,16,6,0FFh
sh_brick db 0,0,16,16,4,0FFh
sh_qcoin db 0,0,16,16,14, 6,4,8,4,15,0FFh
sh_qmush db 0,0,16,16,10, 4,4,4,8,4, 6,8,4,4,15,0FFh
sh_empty db 0,0,16,16,11,0FFh
sh_pipe db 0,0,16,16,2,0FFh
sh_coin db 4,2,8,12,14,0FFh
sh_flag db 0,0,16,16,15,0FFh
mushroom_shape db 0,0,6,12,2, 3,6,6,6,15, 3,2,2,2,15,0FFh

mario_sprite:
    ; Head
    db 0,0,4,4,4,4,0,0
    db 0,4,4,4,4,4,4,0
    db 6,6,14,14,14,14,6,6
    db 6,14,14,14,14,14,14,6

    ; Body and arms
    db 0,4,4,4,4,4,4,0
    db 4,4,4,4,4,4,4,4
    db 0,1,1,1,1,1,1,0
    db 0,1,1,1,1,1,1,0

    ; Legs
    db 0,6,6,0,0,6,6,0
    db 0,6,6,0,0,6,6,0

    ; Shoes
    db 6,6,6,0,0,6,6,6
    db 6,6,6,0,0,6,6,6
goomba_sprite:
    db 0,0,4,4,4,4,0,0
    db 0,4,4,4,4,4,4,0
    db 4,4,6,6,6,6,4,4
    db 0,4,6,6,6,6,4,0
    db 0,0,4,4,4,4,0,0
    db 0,4,4,4,4,4,4,0
    db 4,4,0,0,0,0,4,4
    db 4,4,0,0,0,0,4,4

    goomba_flat_shape:
    db 0,0,16,4,4
    db 2,0,2,2,14
    db 12,0,2,2,14
    db 0FFh
koopa_sprite:
    db 0,0,14,14,14,14,0,0
    db 0,14,14,14,14,14,14,0
    db 14,14,2,2,2,2,14,14
    db 14,14,2,10,10,2,14,14
    db 0,2,2,2,2,2,2,0
    db 0,2,2,2,2,2,2,0
    db 0,0,14,0,0,14,0,0
    db 0,0,14,0,0,14,0,0
koopa_shell_sprite:
    db 0,0,0,0,0,0,0,0
    db 0,2,2,2,2,2,2,0
    db 2,2,10,2,2,10,2,2
    db 2,2,2,2,2,2,2,2
    db 2,2,2,2,2,2,2,2
    db 0,2,2,2,2,2,2,0
    db 0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0

; enemy start data: x[8], dir[8], state[8]
enemy_init dw 96,240,400,520,760,880,640,840
           dw 1,-1,1,-1,1,-1,1,-1
           dw 5,5,5,5,5,5,3,3

enemy_type dw 0,0,0,0,1,1,0,1

; ---- variables ----
hero_x dw 0
hero_y dw 0
hero_previous_y dw 0
hero_x_fp dd 0
hero_y_fp dw 0
hero_on_ground db 0
hero_hp db 0

score dd 0
coins dw 0
lives db START_LIVES
game_time dw START_TIME
second_ticks dw 0
game_state db STATE_TITLE
state_ticks dw 0
menu_selection db 0
menu_key_was_down db 0
pause_was_down db 0
escape_was_down db 0

; cleared by ResetPlayer
zero_start:
hero_vx dw 0
hero_vy dw 0
jump_was_down db 0
air_jumps db 0
camera_x dw 0
invulnerability_ticks dw 0
stomp_chain db 0
mushroom_active db 0
win_phase db 0
mushroom_x dw 0
mushroom_y dw 0
mushroom_dir dw 0
mushroom_vy dw 0
zero_end:

enemy_x times 24 dw 0
enemy_dir equ enemy_x+16
enemy_state equ enemy_x+32
enemy_grace times 16 db 0
enemy_y times 8 dw 144
enemy_vy times 8 dw 0

key_states times 128 db 0
e0_prefix db 0
old_int8 dd 0
old_int9 dd 0
timer_ticks dw 0
last_ticks dw 0
framebuffer_segment dw 0
original_map times MAP_SIZE db 0
level_map times MAP_SIZE db 0

program_end:
