<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## Intro

Curly / Medieval presents

![Underflow Cubed logo](underflow-cubed.png)

my contribution to the four tile category of the TTSKY26a demo competition.
(Logo from the GF180 / BOAT version, not present in the compo version).
Code, graphics, and music by Curly (Toivo Henningsson) of Medieval.

The demo can be seen at https://youtu.be/m0GFAU291TQ (captured from a Verilator simulation).

The demo pushes against the limits of how much computation can be done in a single clock cycle.
**Please check the options section at the end for the version of the chip that you have to see the available options for clock frequency, and how to set `ui_in` accordingly.**

## How it works

The 3d scenes use a custom per scan line rendering algorithm derived from a ray tracing formulation, but sharing computations between different pixels in the same scan line when possible.
Much more details can be found at https://possible-realities.blogspot.com/2026/05/tracing-beam.html.

The synth works in a quite similar way to the one described in https://github.com/toivoh/tt10-demo/blob/main/docs/info.md.
Many of those ideas are described further in https://github.com/toivoh/ttsky25a-pwl-synth/blob/main/docs/info.md, but that synth uses a phase accumulator per voice, instead of calculating voice phases from a shared oscillator.
The synth is sampled at 63 kHz (in the SKY130 version) at almost 10 bit resolution (PWM output from 0 to 800), with delta-sigma modulation to add 4 additional bits of resolution.
The synth has 24 voices, which are evaluated in turn to calculate each sample. One voice is evaluated in 32 cycles.
To support the greater number of voices (Orion Iron Ion supported 12), a faster multiplication algorithm is used to calculate the phase from the global oscillator using a radix 4 Booth multiplier.
Most notes use 4 voices with slightly different detuning (and two different octaves for the organ patch), with 2 voices per note for the chords.

The sequencer puts together the note material from a few different sources:

- the main melody,
- the current chord for the main melody (root note, sus4 or not, fourth note: nothing / 7 chord / double the root on octave up)
- patterns for the bass and accompaniment based on the current chord

All notes except the melody are derived from the curent chord.

Notes are expressed a scale of 7 notes per octave. These are translated to actual pitches using the current key, which can switch between

- A harmonic minor
- C harmonic minor
- C minor
- C dorian
- C mixolydian
- C major

When modulating at the end of many sections, the melody note is initially kept in the current key, while the rest of the notes go to the new key.

While the synth evaluates a new voice every 32 cycles, actually only 23 of those cycles are needed.
The `speedup` option exploits this by letting the user skip some or all of the 9 unused cycles per voice. This will be useful if it turns out that the silicon is too slow to work at the intended 50.4 MHz clock frequency.
Normally, the raster scan generator for VGA spends two cycles per pixel, but when skipping a cycle that is unused by the synth, the corresponding VGA pixel gets only one cycle.
Since the length of the horizontal front porch, active area, back porch, and horizontal sync are all multiples of 16 pixels, skipping cycles like this doesn't alter the relative length of these intervals.

Skipping cycles using the `speedup` option reduces the resolution of the PWM output, which can eventually lead to some clipping.
It also gives the rendering algorithm fewer cycles to compute the pixels for the current scan line, increasing the amount of visual artifacts.

### GF180 version (BOAT version)

This version is adapted to be able to run at half the clock frequency, by adding double line buffers, and repeating each line twice.

While the SKY130 version uses a 10 entry interval FIFO to buffer single color intervals for the current scan line,
the GF180 version uses two 26-entry interval buffers. In the time it takes to emit two scan lines to the VGA signal, it fills one of the interval buffers, and displays the contents from the other buffer twice.

On every other frame, scan lines 0 and 1 are grouped together, then scan lines 2 and 3, etc. On the other frames, scan lines -1 and 0, 1 and 2 etc are grouped together. This creates an interlacing like effect where the full vertical resolution is reproduced in the span of two consecutive frames.

Each interval buffer is implemented using a shift register. Each entry is an interval with 6 length bits (length 1-64) and 2 color index bits (just like the interval FIFO in the original). Consecutive intervals of the same color that are emitted from the rendering are combined into one longer interval. Intervals are then split up into pieces of length max 64 pixels to be emitted into the interval buffer.

When reading the interval buffer, the contents are recirculated so that they are available for the next scan line. To start each scan line, the buffer is circulated to start at the first interval -- fewer than 26 intervals may have been recorded for the current scan line.

The read and write buffers are swapped every two scan lines, and rendering is restarted for the new line, regardless of if it was finished for the previous line. 26 intervals is enough for most lines, but not all of them.
The partial line buffering used in the SKY130 version gives rise to glitches in some parts of the demo. You will find that the double line buffering solution gives rise to different glitches.

To make space for the double line buffers, the GF180 version is 3x2 tiles, compared to 2x2 for the SKY130 version. This was enough space to also add an optional logo to the demo.
The dark purple part of the logo is encoded in an RTL ROM. The rest is calculated from the dark purple part when the corresponding pixels are needed, based on a few extra reads from the RTL ROM.

## How to test

Plug in a [TinyVGA](https://github.com/mole99/tiny-vga) compatible Pmod on the demo board's out Pmod.
Plug in a Pmod compatible with [Mike's audio Pmod](https://github.com/MichaelBell/tt-audio-pmod) on the TT08 demo board's bidir Pmod.
Set all inputs to zero to get the default behavior.
The demo starts directly after reset.

### Options

#### SKY130 version (compo version)

The SKY130 version has the following options mapped to the `ui[7:0]` inputs:

	speedup           = ui[2:0]
	interlace_disable = ui[3]

	advance_x         = ui[6]
	advance_y         = u7[6]

With `interlace_disable=0` (the default), the demo offsets the camera motion between even and odd scan lines. This makes the motion smoother, but edges become more jagged.
With `interlace_disable=1`, edges become less jagged, but in many sections, the image only updates every other frame, causing an apparent frame rate of 30 fps instead of 60.

The 3-bit `speedup` input lets you run the demo at slower clock frequencies and still output a 640x480 @ 60 fps VGA signal, at the cost of more visual artifacts.
The recommended clock frequency is

	(50.4 MHz) * (32 - speedup[1:0]*2 - speedup[2]*3)

that is

	speedup   clock frequency
	0         50400000 Hz
	1         47250000 Hz
	2         44100000 Hz
	3         40950000 Hz
	4         45675000 Hz
	5         42525000 Hz
	6         39375000 Hz
	7         36225000 Hz

The `advance_x` and `advance_y` inputs are used for testing in GL simulation, and should normally be kept at 0. They cause the demo to skip ahead, and interfere with the VGA timing.

#### GF180 version (BOAT version)

The GF180 version has the following options mapped to the `ui[7:0]` inputs:

	speedup      = ui[2:0]
	speedup_fps  = ui[4:3]
	logo_disable = ui[5]

	advance_x     = ui[6]
	advance_y     = u7[6]

By default, this version contains a logo with the demo's name. Setting `logo_disable=1` disables this.

The 3-bit `speedup` input lets you run the demo at slower clock frequencies and still output a 640x480 at the same frame rate, at the cost of more visual artifacts.
The 2-bit `speedup_fps` input lets you run the demo at slower clock frequencies by reducing the frame rate from the default 60 fps:

	speedup_fps      fps
	0                60
	1                48
	2                40
	3                30

This might cause problems with some VGA monitors, but many VGA monitors will accept a slower fps for what is nominally the 640x480 60 fps VGA mode.
The sample rate of the music will also be reduced proportionally, starting at 31.5 kHz in 60 fps mode.

The two options can be combined.
The recommended clock frequency is

	(25.2 MHz) * (32 - speedup[1:0]*2 - speedup[2]*3) * (fps / 60)

that is

	                60 fps         48 fps         40 fps         30 fps
	speedup
	0         25200000 Hz    20160000 Hz    16800000 Hz    12600000 Hz
	1         23625000 Hz    18900000 Hz    15750000 Hz    11812500 Hz
	2         22050000 Hz    17640000 Hz    14700000 Hz    11025000 Hz
	3         20475000 Hz    16380000 Hz    13650000 Hz    10237500 Hz
	4         22837500 Hz    18270000 Hz    15225000 Hz    11418750 Hz
	5         21262500 Hz    17010000 Hz    14175000 Hz    10631250 Hz
	6         19687500 Hz    15750000 Hz    13125000 Hz     9843750 Hz
	7         18112500 Hz    14490000 Hz    12075000 Hz     9056250 Hz

If the chip doesn't work at one clock frequency, try a lower one, and adjust the `speedup` and `speedup_fps` inputs to match.
If the clock frequency doesn't match the recommendation in the table above, the demo will run faster or slower than intended, including fps.
Timing was closed for a clock frequency of 17.35 MHz in the `max_tt_025C_3v30` corner (worst typical corner), so hopefully the chip should work at somewhere around that frequency.

The `advance_x` and `advance_y` inputs are used for testing in GL simulation, and should normally be kept at 0. They cause the demo to skip ahead, and interfere with the VGA timing.

## External hardware

This project needs
-  a [TinyVGA](https://github.com/mole99/tiny-vga) VGA Pmod.
- [Mike's audio Pmod](https://github.com/MichaelBell/tt-audio-pmod).
