# SimpleTune: in development

**1.2.0 is the released version**, and the [README](../README.md) describes it. This page is for what is
not released yet: what the next version has gained so far, and what is planned.

**On this page:** [Already in the source code](#already-in-the-source-code) ·
[Being worked on now](#being-worked-on-now) ·
[Later](#later-in-versions-that-are-not-decided-yet)

## Already in the source code

### A new sound for the Straight Pipe

In 1.2.0 the Straight Pipe opens the game's own exhaust sound of the car and makes it louder and
raspier. The next version treats the sound as what it is meant to be: an engine with nothing but a pipe
behind it.

- **Recordings of real engines, where the game has them.** Most exhaust sounds of the game are made by
  computer. The game (0.41) also holds recordings of real engines with open pipes, but its cars play them
  only at a certain setting. Four and five cylinders, water-cooled boxer fours and cross-plane V8s now get the
  one that is nearest to their kind of engine, also after an engine swap.
- **The other engine types keep a sound made by computer**, and its tone and loudness are pulled towards those
  recordings at every speed and load: threes, straight sixes, V6s, small air-cooled boxer fours, boxer sixes,
  flat-plane V8s, V10s and V12s.
- **Loudness follows the engine.** Quiet at idle, loud at full throttle near the rev limit, clearly quieter
  with the throttle shut.
- **Crackle on lifting off.** After hard work at high revs the pipe pops when you lift off. The pops get rarer
  and quieter as the pipe cools, stop when the revs are low, and never come at an even beat. They use the
  recordings that the game has for the car's own engine, or for the layout nearest to it. A gear shift or the rev
  limiter gives the game's own bang at most, not the crackle after it.
- **Every car still sounds different.** The length of its pipe sets where it booms, and a turbo makes it quieter
  and duller.
- **Power by engine type.** The gain now comes at high revs, where a real pipe has it, and an engine without
  boost gains less than one with a turbo. The small loss without boost has moved to the middle of the revs.

Old flathead engines, diesels and engines with a sound of another mod keep the tone and loudness of 1.2.0.
The new power curve applies to them too, and the crackle to those that burn petrol. SimpleTune still
contains no sound files. Every sound is the game's own.

**What it is based on**

- **Tone.** 33 of the 42 exhaust sounds of the game (0.41), without the old flatheads and most diesels, were
  played outside the game at eight engine speeds, with full load and with the throttle shut. They were compared
  with the average of ten files that hold six different recordings. The mean difference in tone went from
  5.1 to 2.7 dB. The recordings themselves are 3.2 dB away from that average.
- **Loudness.** The rise with the revs is the one measured on a 1.5 l four cylinder
  ([Moustafa 1989](https://journals.ekb.eg/article_25871_00df6c1bb8333f1ae745727c083791c3.pdf)), taken at 0.75 of
  its real size. A turbo takes 5 to 10 dB off an open exhaust
  ([US EPA](https://nonoise.org/epa%20index/roll9/roll9doc31.pdf), trucks) and shutting the throttle 5 to 10 dB
  ([US DOT](https://rosap.ntl.bts.gov/view/dot/30592/dot_30592_DS1.pdf), diesel machines). The mod takes 3 to 5 dB
  off for a turbo and 6 dB for a shut throttle.
- **Crackle.** What decides when a real engine pops, that it needs a hot pipe and fuel that is still
  injected, and that it stops at low revs, comes from patents and engine control software. In a
  [British test](https://assets.publishing.service.gov.uk/media/656f5fd09462260721c5696e/work-order-T0218-roadside-vehicle-noise-measurements-phase-3-part-b.pdf)
  one Focus ST was about 20 dB louder on lifting off when it was tuned to pop.
- **Power.** Dyno runs without boost: an [open pipe against mufflers](https://www.streetmusclemag.com/?p=6157) on a
  V8 (+1.7 %) and a [freer exhaust with new manifolds](https://autospeed.com.au/cms/a_108186/article) on a Falcon six
  (+6 %). With a turbo: a [downpipe with a tune made for it](https://dsportmag.com/?p=29104) on a Subaru WRX (+6 % at
  the peak, nothing below 4500 RPM) and a
  [whole exhaust](https://www.cartechbooks.com/blogs/techtips/talonexhaus) on an Eagle Talon (+10 %, with a little
  more boost). On one Holden the catalyst and the rear muffler made about half of the
  [back pressure](https://autospeed.com.au/cms/a_111109/printarticle). The pipe keeps the rest. No test of a car
  with nothing but a pipe against its stock exhaust was found.

**What is simplified or made up**

- **Which sound an engine gets** is a choice. An engine that gets a recording sounds like the engine that was
  recorded, not like the real model of your car.
- **Crackle.** A bare pipe alone does not make an engine pop. The engine's control unit has to let some fuel
  through. The mod acts as if every petrol engine did that. How many pops come and how fast they
  fade is made up, as no measurement of it was found. Threes, V10s, boxer sixes and flat-plane V8s borrow
  the pops of another layout.
- **Loudness.** The game limits how loud it can get. Next to a real one the pipe is too quiet at full throttle and
  the pops stand out less: they reach the game's limit. In the game (0.41) the Covet and the D-Series V8 measured
  16 to 18 dB louder than with their own exhaust. At low revs and full throttle the pipe can be quieter than the
  game's most open race exhausts.
- **Power.** The most an engine can gain at any speed is 4 % without boost and 10 % with it. The loss in the
  middle of the revs, up to 2 %, is a guess: some engines lose a little there and others don't.

## Being worked on now

Nothing at the moment.

## Later, in versions that are not decided yet

- **3D models for the Straight Pipe.** So far the pipe does
  [not change the looks](../README.md#straight-pipe). The plan is to give every car its own model
  over time. The first ones are for the ETK 800-Series, K-Series and I-Series and the Autobello
  Piccolina.
