import json, os, queue, sys, threading, time

import numpy as np
import sounddevice as sd

# Work from the folder this script is in
os.chdir(os.path.dirname(os.path.abspath(__file__)))

COMMAND_FILE = "whisper_command.json"
OUTPUT_FILE = "whisper_output.txt"
READY_FILE = "whisper_ready.flag"
SAMPLE_RATE = 16000
BLOCK = 2048
CHUNK_SECONDS = 20

# Everything is logged, because the window is hidden when run from the hotkeys
log = open("whisper_log.txt", "w", encoding="utf-8", buffering=1)

def say(msg):
    log.write(msg + "\n")
    if sys.stdout:
        print(msg.encode("ascii", "replace").decode(), flush=True)

q = queue.Queue()

def load_model():
    import transcribe_cpp
    with open("config.json", encoding="utf-8-sig") as f:
        name = json.load(f)["model"]
    path = os.path.join("models", "whisper-%s-Q8_0.gguf" % name)
    devices = transcribe_cpp.backends()
    for d in devices:
        say("Found: %s (%s, %s)" % (d.description, d.kind, d.device_type))
    # Prefer a real graphics card, then built-in graphics, then the processor
    for kind in ("gpu", "igpu"):
        for d in sorted((d for d in devices if d.device_type == kind), key=lambda d: -d.memory_total):
            try:
                model = transcribe_cpp.Model(path, device=d)
                say("Using %s with the %s model" % (d.description, name))
                return model
            except Exception as e:
                say("Could not use %s: %s" % (d.description, e))
    say("Using the processor with the %s model" % name)
    return transcribe_cpp.Model(path, backend="cpu")

class Session:
    """One dictation: records, and transcribes in chunks while you talk."""
    def __init__(self, engine):
        self.engine = engine
        self.parts = []
        self.texts = []
        self.done = 0  # number of audio blocks already transcribed
        self.stop_flag = threading.Event()
        while not q.empty():
            q.get_nowait()
        self.stream = sd.InputStream(samplerate=SAMPLE_RATE, channels=1, blocksize=BLOCK,
                                     callback=lambda data, *a: q.put(data.copy()))
        self.stream.start()
        self.worker = threading.Thread(target=self.run, daemon=True)
        self.worker.start()

    def collect(self):
        while not q.empty():
            self.parts.append(q.get())

    def send(self, end):
        audio = np.concatenate(self.parts[self.done:end], axis=0).flatten()
        self.done = end
        try:
            text = " ".join(self.engine.run(audio).text.split())
            if text:
                say("  " + text)
                self.texts.append(text)
        except Exception as e:
            say("Error: %s" % e)

    def run(self):
        need = CHUNK_SECONDS * SAMPLE_RATE // BLOCK
        while not self.stop_flag.is_set():
            self.collect()
            if len(self.parts) - self.done >= need:
                self.send(len(self.parts))
            time.sleep(0.1)

    def stop(self):
        self.stream.stop()
        self.stream.close()
        self.stop_flag.set()
        self.worker.join()  # let the current chunk finish, so no words are lost
        self.collect()
        if len(self.parts) > self.done:
            self.send(len(self.parts))
        return " ".join(self.texts)

def main():
    for f in (COMMAND_FILE, OUTPUT_FILE, READY_FILE):
        if os.path.exists(f):
            os.remove(f)
    try:
        engine = load_model().session()
        engine.run(np.zeros(SAMPLE_RATE, dtype=np.float32))  # warm up, so the first dictation is quick
    except Exception as e:
        say("Could not start: %s" % e)
        raise SystemExit(1)
    session = None
    open(READY_FILE, "w").close()
    say("Whisper ready")
    while True:
        if os.path.exists(COMMAND_FILE):
            try:
                with open(COMMAND_FILE, encoding="utf-8-sig") as f:
                    action = json.load(f).get("action")
                os.remove(COMMAND_FILE)
            except Exception:
                time.sleep(0.1)
                continue
            if action == "start" and session is None:
                try:
                    session = Session(engine)
                    say("Listening...")
                except Exception as e:
                    say("Microphone error: %s" % e)
            elif action == "stop":
                text = ""
                try:
                    if session is not None:
                        text = session.stop()
                except Exception as e:
                    say("Error: %s" % e)
                session = None
                with open(OUTPUT_FILE + ".tmp", "w", encoding="utf-8") as out:
                    out.write(text)
                os.replace(OUTPUT_FILE + ".tmp", OUTPUT_FILE)
        time.sleep(0.05)

if __name__ == "__main__":
    main()
