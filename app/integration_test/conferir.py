#!/usr/bin/env python3
"""Mede cada vídeo que o app fez (e a altura do som) e junta o primeiro, o meio e o último quadro numa folha."""
import json
import pathlib
import re
import subprocess
import sys

for v in sorted(pathlib.Path(sys.argv[1]).glob("*.mp4")):
    d = json.loads(subprocess.run(["ffprobe", "-v", "error", "-show_format", "-show_streams", "-of", "json", str(v)],
                                  capture_output=True, text=True).stdout or "{}")
    if not d.get("streams"):
        print(f"{v.name:26} ILEGÍVEL")
        continue
    img = next(s for s in d["streams"] if s["codec_type"] == "video")
    som = next((s["codec_name"] for s in d["streams"] if s["codec_type"] == "audio"), "sem som")
    if som != "sem som":                          # -91 dB é silêncio absoluto; o som tem de acabar junto com a imagem
        r = subprocess.run(["ffmpeg", "-i", str(v), "-vn", "-af", "volumedetect", "-f", "null", "-"], capture_output=True, text=True)
        som += " " + "/".join(re.findall(r"(?:mean|max)_volume: (\S+)", r.stderr)) + " dB"
        a = next(s for s in d["streams"] if s["codec_type"] == "audio")
        som += f", de {float(a['start_time']):.2f} a {float(a['start_time']) + float(a['duration']):.2f} s"
    n, dur = int(img.get("nb_frames", 0)), float(d["format"]["duration"])
    print(f"{v.name:26} {dur:6.2f} s  {img['width']}x{img['height']}  {img['codec_name']}  {n / dur:5.1f} q/s  "
          f"{int(d['format']['bit_rate']) / 1e6:5.2f} Mb/s  {som}")
    quais = "+".join(f"eq(n\\,{i})" for i in sorted({0, 1, n // 2, max(0, n - 2), max(0, n - 1)}))
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(v), "-vf", f"select='{quais}',scale=-2:420,tile=5x1:padding=6",
                    "-vsync", "0", "-frames:v", "1", "-q:v", "4", str(v.with_suffix(".jpg"))])
