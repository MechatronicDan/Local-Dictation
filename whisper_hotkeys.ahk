; ────────────────────────────────
; Whisper Hotkeys v4 - Fixed & Robust
; -------------------------------

#Requires AutoHotkey v2.0
#SingleInstance Force

baseDir := A_ScriptDir  ; the folder this script is in

; Ensure folder exists
if !DirExist(baseDir)
{
    MsgBox "❌ Folder does not exist: " baseDir
    ExitApp
}

pythonScript := baseDir "\whisper_service.py"
commandFile := baseDir "\whisper_command.json"
outputFile := baseDir "\whisper_output.txt"
readyFile := baseDir "\whisper_ready.flag"
delay := 100  ; Increased delay for reliability

; Track if service is running
serviceRunning := false
pythonPID := 0
isListening := false

; Close Python and the speech engine together
StopService(*) {
    global pythonPID
    if pythonPID != 0 && ProcessExist(pythonPID)
        RunWait "taskkill /PID " pythonPID " /T /F", , "Hide"
}
OnExit StopService

; ----------------------------
; Toggle Whisper Service - Ctrl+Alt+Shift+D
^!+d::
{
    global serviceRunning, pythonPID, isListening
    
    if !serviceRunning {
        ; Start the service
        try {
            ; Clean up any old files
            if FileExist(commandFile)
                FileDelete(commandFile)
            if FileExist(outputFile)
                FileDelete(outputFile)
                
            if FileExist(readyFile)
                FileDelete(readyFile)
                
            python := "python"
            if FileExist(baseDir "\python_path.txt")
                python := Trim(FileRead(baseDir "\python_path.txt", "UTF-8"), " `r`n")
            Run '"' python '" "' pythonScript '"', baseDir, "Hide", &pythonPID
            isListening := false
            ToolTip "⏳ Whisper Service Starting..."
            ; Wait until Python says the model has loaded (up to 2 minutes)
            start := A_TickCount
            while !FileExist(readyFile) {
                if !ProcessExist(pythonPID) || A_TickCount - start > 120000
                    throw Error("See whisper_log.txt to find out why.")
                Sleep 200
            }
            serviceRunning := true
            ToolTip "✅ Whisper Service Ready!"
            Sleep 1500
            ToolTip
        } catch as err {
            StopService()
            MsgBox "❌ Failed to start Whisper service:`n" err.Message
            serviceRunning := false
        }
    } else {
        ; Stop the service
        try {
            isListening := false
            if pythonPID != 0 {
                StopService()
            }
            serviceRunning := false
            pythonPID := 0
            
            ; Clean up files
            if FileExist(commandFile)
                FileDelete(commandFile)
            if FileExist(outputFile)
                FileDelete(outputFile)
                
            ToolTip "❌ Whisper Service Stopped"
            Sleep 1500
            ToolTip
        } catch as err {
            MsgBox "❌ Error stopping service:`n" err.Message
        }
    }
}

; ----------------------------
; Start dictation - Ctrl+Shift+W
^+w::
{
    global serviceRunning, isListening
    
    if !serviceRunning {
        ToolTip "⚠️ Start service first (Ctrl+Alt+Shift+D)"
        Sleep 2000
        ToolTip
        return
    }
    
    if isListening {
        ToolTip "⚠️ Already listening!"
        Sleep 1000
        ToolTip
        return
    }
    
    try {
        ; Ensure command file doesn't exist
        if FileExist(commandFile)
            FileDelete(commandFile)
            
        file := FileOpen(commandFile, "w")
        if !IsObject(file)
        {
            MsgBox "❌ Cannot open command file: " commandFile
            return
        }
        file.Write('{"action": "start"}')
        file.Close()
        Sleep delay
        isListening := true
        ToolTip "🎙️ Whisper Listening..."
    } catch as err {
        MsgBox "❌ Error starting dictation:`n" err.Message
        isListening := false
    }
}

; ----------------------------
; Stop dictation and paste - Ctrl+Shift+X
^+x::
{
    global serviceRunning, isListening
    
    if !serviceRunning {
        ToolTip "⚠️ Service not running"
        Sleep 2000
        ToolTip
        return
    }
    
    if !isListening {
        ToolTip "⚠️ Not currently listening"
        Sleep 1000
        ToolTip
        return
    }
    
    try {
        ; Ensure command file doesn't exist
        if FileExist(commandFile)
            FileDelete(commandFile)
            
        file := FileOpen(commandFile, "w")
        if !IsObject(file)
        {
            MsgBox "❌ Cannot open command file: " commandFile
            return
        }
        file.Write('{"action": "stop"}')
        file.Close()
        Sleep delay
        isListening := false
        ToolTip "⏳ Transcribing..."

        ; Wait for result with timeout
        startTime := A_TickCount
        while (A_TickCount - startTime < 180000) {  ; 3 minute timeout for slower laptops
            if FileExist(outputFile) {
                Sleep 500  ; Ensure file is fully written
                try {
                    resultText := FileRead(outputFile, "UTF-8")
                    FileDelete(outputFile)
                    if resultText = "" {
                        ToolTip "⚠️ No speech heard"
                        Sleep 1500
                        ToolTip
                        return
                    }
                    A_Clipboard := resultText
                    ToolTip
                    Send "^v"
                    return
                } catch as err {
                    ToolTip "❌ Error reading result"
                    Sleep 2000
                    ToolTip
                    return
                }
            }
            Sleep 100
        }
        ToolTip "❌ Timeout waiting for transcription"
        Sleep 2000
        ToolTip
    } catch as err {
        MsgBox "❌ Error stopping dictation:`n" err.Message
        isListening := false
    }
}