# Motion templates

**Since batch 9 the app's templates are native Lottie** (`lottie/`: `build.py` writes 20 templates × 3 aspects into
`Sources/ManyMotions/Resources/LottieTemplates`; rendered by lottie-ios, the same path as imported Lottie clips, so
preview == export, no download). Every template is checked by the animation harness (`scripts/animation-check.sh`,
`docs/parity/animation/RESEARCH.md`). The Remotion compositions below are kept as an optional path, listed only when
`motionTemplatesRemotion` (UserDefaults) or `MANYMOTIONS_REMOTION_TEMPLATES=1` is set.

## Remotion (optional)

Motion-graphics templates for ManyMotions for Mac, written as [Remotion](https://www.remotion.dev) compositions.
Each template is parameterised by text, numbers, colours (`accent`, `background`, `ink`), font, duration, aspect
(16:9, 9:16, 1:1) and a transparent-background switch; layout templates also take the user's clip.

- `src/catalog.json` — the single list of templates: id, category, use-case tags, kind (`full`, `overlay`, `slot`),
  default length, editable fields and their example values. The app reads a copy of it.
- `src/templates/*.tsx` — the compositions (`motion`, `layout`, `title`, `fx`), sharing `src/lib/core.tsx`
  (stage, timing and easing helpers, fonts) and `src/lib/slot.tsx` (the video slot).
- `public/fonts` — OFL fonts copied from the app's bundled fonts.
- `public/preview/presenter.mp4` — an AI-generated presenter clip (ManyMotions, Kling 3.0 Turbo) used only to render previews.

## Scripts

```bash
npm install
npm run studio                         # Remotion Studio for designing
node scripts/bundle.mjs                # build/bundle (serve URL for every render)
node scripts/frames.mjs <dir> 16:9 all # design check: stills at 15/40/70/95 %
node scripts/render-previews.mjs       # gallery previews + posters into ../Sources/ManyMotions/Resources/MotionTemplates
node scripts/render.mjs job.json       # one render (what the app runs)
scripts/pack-runtime.sh                # build/motion-runtime-darwin-arm64.tar.gz (the app's downloadable renderer)
```

## How the app renders

`apply_motion_template` (agent/MCP tool) and the Templates page write a job file and run
`node render.mjs job.json` from the motion runtime (`~/Library/Application Support/ManyMotions/MotionRuntime-1`,
downloaded once from the `motion-runtime-1` GitHub pre-release; `MANYMOTIONS_MOTION_RUNTIME` can point at this
folder during development). Overlays render as ProRes 4444 with alpha, full-frame templates as H.264; the file is
installed into the project package and placed on a new top track.

## Licence

Remotion is not open source. It is source-available under the [Remotion License](https://www.remotion.dev/license)
(copy in `node_modules/remotion/LICENSE.md`, shipped as `REMOTION-LICENSE.md` in the runtime):

- Free for individuals, for-profit organisations with **up to 3 employees**, and non-profits.
- Larger companies need a paid Company License; rendering inside a product used by customers may fall under
  Remotion's "Automators" pricing (per-render). Check the current terms at remotion.dev/license before shipping
  this to users if the company has more than 3 employees.

The app (GPLv3) does not link Remotion: it starts a separate Node process with a separately downloaded runtime.
Our template code in this folder is GPLv3 like the rest of the repository.
