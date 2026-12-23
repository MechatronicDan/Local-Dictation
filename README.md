# Dictation

## [Download for Windows](https://github.com/MechatronicDan/dictation/releases/latest)

Pick **Dictation-Windows.zip** under Assets.

Talk, and it types. A local Whisper dictation tool for Windows that works with AMD, NVIDIA and Intel graphics. It picks your best graphics card by itself, or uses the processor if there isn't one. Your audio stays on your PC.

## Install

1. Download the zip, right-click it and choose **Extract All**.
2. Double-click **Setup.bat**,
3. **pick a model** and **choose whether it starts with Windows (Starts the detection to run. Only runs if you press the hotkeys)**.

Setup installs anything missing: Python, AutoHotkey v2, the Visual C++ Runtime, a few Python packages (including [transcribe.cpp](https://github.com/handy-computer/transcribe.cpp), which runs Whisper) and your model.

It installs to a `Dictation` folder inside your user folder, so you can delete the download afterwards.

***Make sure to select your sound input in window's settings!*** 

## Hotkeys

| Keys | Action |
|---|---|
| Ctrl+Alt+Shift+D | Start or stop the service |
| Ctrl+Shift+W | Start listening |
| Ctrl+Shift+X | Stop and paste |

## Models

| Model | Download | For |
|---|---|---|
| base | 85 MB | Low end: older laptops, no graphics card |
| small | 270 MB | Mid to low: built-in graphics |
| medium | 832 MB | Mid to high: graphics card with 4 GB+ |
| large-v3-turbo | 886 MB | High: graphics card with 6 GB+ |

Run **Setup.bat** again to change the model or the startup choice.

## Troubleshooting

Open `whisper_log.txt` in your `Dictation` folder. It shows which graphics card is being used and any errors.

If the hotkeys do nothing after a restart, press the Windows key, type **Dictation** and open it.
