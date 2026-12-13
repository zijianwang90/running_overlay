# Measuring component and export performance

## Reference export

The baseline at `090447b` uses the public synthetic run and the bundled Easy
Run template (nine elements). Five consecutive five-second segments produce
25 seconds of 1920 × 1080 ProRes 4444 at 30 fps with 5 layer samples per
second. Use the same inputs before and after a change.

Configure `SKIA_DIR` for the [pinned m159 SDK](skia-sdk.md), then run from
the repository root with an awake display.

```sh
export SKIA_GPU=1 SKIA_GRAPHITE=1 RUNNING_OVERLAY_SKIA_BACKEND=graphite
swift build -c release
out=$(mktemp -d "${TMPDIR:-/tmp}/overlay-baseline.XXXXXX")
for run in warmup 1 2 3; do
  .build/release/RunningOverlay --benchmark-template-segments \
    Tests/RunningOverlayTests/Fixtures/Activities/synthetic-run.fit \
    --template Sources/RunningOverlay/Resources/Templates/EasyRun.rotemplate \
    --segments 5 --segment-duration 5 --codec proRes4444 \
    --benchmark-output "$out/$run" || break
done
echo "$out"
```

Read each `export_profile_*.json`. Confirm `buildConfiguration = release`,
`renderPath = skiaMetal`, 750 output frames and 125 rendered frames.
The command's initial layout estimate can differ from the actual profile.
Exclude the warm-up and take each metric's median across the three exports.

Measured on Apple M3, macOS 27.2.1, Swift 6.4.2, m159 Graphite on Metal.

| Profile field | Run 1 | Run 2 | Run 3 | Median |
|---|---:|---:|---:|---:|
| `totalDuration` (s) | 2.376 | 2.376 | 2.368 | 2.376 |
| `imageRenderDuration` (s) | 1.794 | 1.796 | 1.787 | 1.794 |
| `writerWaitDuration` (s) | 0.164 | 0.167 | 0.168 | 0.167 |
| `frameDurationP50` (ms) | 0.031 | 0.031 | 0.030 | 0.031 |
| `frameDurationP95` (ms) | 14.370 | 14.262 | 14.143 | 14.262 |
| `renderDurationP95` (ms) | 15.615 | 15.889 | 15.576 | 15.615 |

Most output frames reuse a rendered sample, which explains the small frame
median. Use the render percentile to investigate expensive samples. These
numbers measure export on one machine. They do not establish preview latency,
peak memory, or a portable CI threshold. Compare like builds on the same
hardware and repeat noisy results. Keep MOVs, profiles and local paths out
of Git. See [Export performance](../export-performance.md) for profiling
fields, codec comparisons and the larger benchmark matrix.

## Targeted follow-up measurements

- **Long activities.** Before changing `ActivityTimeline`, measure cumulative
  elevation and recovery heart rate separately on synthetic records. Compare
  sequential and random queries, missing samples, partial climbs and lap
  boundaries. Verify values against the original implementation.
- **Component resolution.** Profile a full-range series separately from a
  moving window. Count provider calls per sample and check invalidation after
  an activity, definition or parameter change. Repeated use of the same
  signal can hide work behind a single frame time.
- **Preview.** With a fixed canvas and layout, record playback, scrubbing and
  dragging separately in Instruments. Compare frame intervals, main-thread
  work and peak memory. Check selection bounds after a text change. The
  [runtime guide](component-runtime.md) explains preview frame reuse.

These scenarios require their own before/after measurements. Easy Run alone
cannot establish a speedup for a query it never performs.
