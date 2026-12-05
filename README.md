# MARIO GAME — COAL Semester Project

## Project Overview
This project is a Mario-style game developed in 8086 Assembly Language using NASM. It uses VGA Mode 13h for graphics and runs in DOSBox.

The project demonstrates concepts from Computer Organization and Assembly Language, including:
- 8086 registers and instructions
- Memory addressing and data storage
- Keyboard and timer interrupts
- Procedures and modular programming
- VGA graphics and framebuffer handling
- Collision detection and game logic

## Team Members

| Name | 
|---|---|
| Ali Mardan | 
| Tauheed Ahmed |
| Aun Shah | 

## GitHub Repository
[https://github.com/alimian1906-debug/MARIO-GAME-](https://github.com/alimian1906-debug/MARIO-GAME-)

## Requirements
- NASM assembler
- DOSBox
- Windows (or another operating system capable of running DOSBox)

## How to Build and Run

1. Download or clone this repository.
2. Open the project folder in DOSBox.
3. Assemble the source file using NASM:

```bash
nasm -f bin Project.asm -o Project.COM
```

4. Run the compiled game:

```bash
Project.COM
```

If the repository includes a `build.bat` file, it can also be used to assemble the project on Windows.

## Game Controls

| Key | Action |
|---|---|
| Left Arrow | Move left |
| Right Arrow | Move right |
| Up Arrow | Jump |
| Space | Jump |
| Enter | Select / Continue |
| Esc | Exit or return, depending on the game state |

## Main Game Features
- Mario-style side-scrolling gameplay
- VGA Mode 13h graphics
- Tile-based level design
- Player movement and jumping
- Enemies, including Goombas and Koopas
- Coins and score tracking
- Question blocks and power-ups
- Bricks and pipes
- Collision detection
- Player health and lives
- Timer and game states
- Pause, game-over, and level-completion screens

## Memory and Graphics
The game uses a separate framebuffer in memory to prepare the screen before displaying it. The framebuffer is copied to VGA memory at segment `A000h` to display the graphics in Mode 13h.

## Interrupts
The project uses keyboard and timer interrupt handling for input and game timing. Interrupt vectors are restored before the program exits.

## Known Limitations
- The game is designed for the DOSBox environment.
- Performance and keyboard behavior may vary in other emulators.
- Any additional limitations discovered during testing should be documented here.

## Team Contributions
Add the actual contribution of each member below:

- **Ali Mardan (25F-0120):** [Add contribution]
- **Tauheed Ahmed (25F-0046):** [Add contribution]
- **Aun Shah (22F-3143):** [Add contribution]

## Academic Integrity
This project was developed as a group submission for the Computer Organization and Assembly Language (COAL) course. All team members are responsible for understanding and explaining the submitted work.