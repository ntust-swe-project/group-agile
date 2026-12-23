# Credits

## External assets

No downloaded third-party art, audio or code assets, and one font (Noto Sans TC,
see below). AI-generated art is
listed here.

- Story 009 (colonists, `assets/art/colonists/`): generated with Meshy (paid
  plan): concept images (gpt-image-2 through Meshy), 3D models (meshy-7.1),
  auto-rigging and preset animations. Rendered to 2D sheets with Blender 5.1 by
  `tools/colonist_bake/`. The 3D files are not in the repository.
- Prototype #52: room backgrounds (`assets/art/rooms/`) and portraits
  (`assets/art/portraits/`) generated with gpt-image-2 or nano-banana-pro
  through Meshy; the repair motion with Meshy text-to-motion.
- Prototype #52: sound effects (`assets/audio/`) are synthesised by
  `tools/sfx/make_sfx.py`; no samples.
- Prototype #56: machine sprites (`assets/art/machines/`) generated with gpt-image-2
  through Meshy and cut by `tools/machine_art/cut.py`; the extra colonist motions
  come from Meshy's animation library. Newcomers are recoloured in a shader.
- Prototype #58: gun, hull, rocks and capsule (`assets/art/defence/`) generated with
  gpt-image-2 through Meshy and cut by `tools/defence_art/cut.py`.

- Story 008 (side-view station): the background (space, stars, planet limb,
  station hull), the rooms, stairs and the colonist silhouettes are all drawn
  in code with Godot's 2D drawing calls. Nothing was downloaded, so there is no
  CC0 (or other) licensed asset to list.
- Text uses Godot's built-in default font (Open Sans SemiBold, bundled with the
  engine under SIL OFL 1.1; see Godot's `COPYRIGHT.txt`). The engine itself is
  MIT licensed.
- Chinese text uses `assets/fonts/noto_sans_tc_subset.woff2`: Noto Sans TC
  (Adobe and Google, SIL OFL 1.1, licence in `assets/fonts/OFL.txt`), cut down to
  5897 characters by `tools/font/subset.py`.

If a CC0 asset is added later, list it here with its
source URL, author and licence before merging.
