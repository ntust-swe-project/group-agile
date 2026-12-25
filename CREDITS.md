# Credits

## External assets

Downloaded assets: two fonts and one set of key icons. No downloaded audio or
code. AI-generated art is listed here too.

- Story 009 (colonists, `assets/art/colonists/`): generated with Meshy (paid
  plan): concept images (gpt-image-2 through Meshy), 3D models (meshy-7.1),
  auto-rigging and preset animations. Rendered to 2D sheets with Blender 5.1 by
  `tools/colonist_bake/`. The 3D files are not in the repository.
- Story 010 (room backgrounds, `assets/art/rooms/`): generated with Meshy
  (gpt-image-2 or nano-banana-pro), then muted by `tools/room_art/mute.py`.
- Story 011 (colonist cards, `assets/art/portraits/`): generated with Meshy
  (gpt-image-2 or nano-banana-pro). The sound effects (`assets/audio/`) are
  synthesised by `tools/sfx/make_sfx.py`; no samples.

- Story 012 (start menu background): station hull and rocks
  (`assets/art/defence/`) generated with gpt-image-2 through Meshy, taken from
  prototype #58.
- Story 012 (key hints): key caps in `assets/art/keys/` are the outline keys of
  Input Prompts 1.1a by Kenney, CC0 1.0 (`assets/art/keys/LICENSE.txt`), from
  https://kenney.nl/assets/input-prompts, copied from the unchanged files in
  https://github.com/NodotProject/nodot.
- Story 012 (start menu title): Saira Condensed SemiBold
  (`assets/fonts/saira_condensed_semibold.ttf`) by The Saira Project Authors,
  SIL OFL 1.1 (`assets/fonts/saira_condensed_OFL.txt`), from
  https://github.com/google/fonts/tree/main/ofl/sairacondensed.

- Story 013 (Chinese text): Noto Sans TC (`assets/fonts/noto_sans_tc_subset.woff2`)
  by Adobe and Google, SIL OFL 1.1 (`assets/fonts/noto_sans_tc_OFL.txt`), from
  https://github.com/google/fonts/tree/main/ofl/notosanstc, cut down to 5897
  characters by `tools/font/subset.py`.
- Story 014 (machines in Colony mode, `assets/art/machines/`): generated with
  gpt-image-2 through Meshy and cut by `tools/machine_art/cut.py`, taken from
  prototype #56. The stock icons are drawn in code.
- Full colony mode (from prototypes #52, #56 and #58): its room backgrounds
  (`assets/art/rooms/full_mode/`), crew picture (`assets/art/portraits/crew.webp`),
  extra machines, gun, rocks and capsule were generated with gpt-image-2 or
  nano-banana-pro through Meshy and cut by `tools/machine_art/cut.py` and
  `tools/defence_art/cut.py`. The extra colonist motions
  (`assets/art/colonists/full_mode/`) come from Meshy's text-to-motion and
  animation library. Newcomers are recoloured in a shader. Its sound effects are
  synthesised by `tools/sfx/make_sfx.py`; no samples.

- Story 008 (side-view station): the background (space, stars, planet limb,
  station hull), the rooms, stairs and the colonist silhouettes are all drawn
  in code with Godot's 2D drawing calls. Nothing was downloaded, so there is no
  CC0 (or other) licensed asset to list.
- Other text uses Godot's built-in default font (Open Sans SemiBold, bundled with the
  engine under SIL OFL 1.1; see Godot's `COPYRIGHT.txt`). The engine itself is
  MIT licensed.

If a CC0 asset is added later, list it here with its
source URL, author and licence before merging.
