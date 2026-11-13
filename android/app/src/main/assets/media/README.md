# Demonstration media

Original synthetic fixtures generated for TrainerWorkspace, without recordings,
third-party music or footage. These files may be used and redistributed with
this project. No network or TrainerWorkspace credentials are required.

- `tone.wav`: three seconds of a quiet 440 Hz sine wave, mono PCM, 22050 Hz.
- `motion.mp4`: four seconds of generated moving test patterns, H.264, 320×180,
  15 fps, no audio.

Reproduce with FFmpeg (the app does not depend on FFmpeg):

```sh
ffmpeg -f lavfi -i sine=frequency=440:sample_rate=22050:duration=3 -af volume=0.08 -c:a pcm_s16le -y tone.wav
ffmpeg -f lavfi -i testsrc2=size=320x180:rate=15:duration=4 -c:v libx264 -pix_fmt yuv420p -movflags +faststart -y motion.mp4
```
