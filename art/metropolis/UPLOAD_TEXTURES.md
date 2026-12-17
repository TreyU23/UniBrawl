# Uploading the Metropolis textures

Roblox can only show images that are uploaded to your account or group. Until then every id in
`src/shared/MetropolisAssets.luau` is empty and those surfaces get no texture. You can do this in any
order, a few at a time: each empty id is simply skipped.

## 1. Upload these 18 PNGs

From `art/metropolis/textures/`:

| Where it goes | Files |
| --- | --- |
| Building fronts | `facade_stone.png`, `facade_glass.png`, `facade_brick.png` |
| Ground and roofs | `asphalt.png`, `sidewalk.png`, `concrete.png`, `grass.png`, `roof.png` |
| Floor art | `medallion.png`, `training_pad.png`, `spawn_ring.png` |
| Props | `wood_crate.png`, `container_red.png`, `container_teal.png`, `container_ochre.png`, `awning_red.png`, `awning_teal.png`, `awning_gold.png` |

Skip the rest (`*_emit`, `*_mask`, `foliage`, `steel` and so on): the game has no slot for them.

Use one of these. Menu names may have moved since this was written.

* **Studio Asset Manager** (easier for many files): open your place, open the Asset Manager from the
  *Window* menu or *Home* tab, choose the inventory to upload to, click the import button and select the
  files.
* **Creator Hub** (create.roblox.com): *Creations > Development Items*, then upload under Decals (or Images, if
  it offers that).

If a group owns the game, upload to that group's inventory, otherwise the game may not be allowed to use
the images. Uploads go through moderation, so a new image may stay blank for a while.

## 2. Get the image id, not the Decal id

An image uploaded as a **Decal** gets two assets with different ids: the Decal, and the Image inside it.
The game's code needs the **Image** id. Studio's Properties window converts a pasted Decal id for you, but
code that sets a `Texture` property reportedly does not (this comes from Roblox developer forum threads,
not official documentation), so the surface may stay blank.

* **You have an Image asset:** right-click it in the Asset Manager and choose *Copy Asset ID*.
* **You have a Decal, or are not sure:** in Studio, insert a `Decal` into any part, paste the id into its
  texture property in the Properties window (`Texture`, or `ColorMapContent` in newer Studio versions) and
  press Enter. Studio should replace it with the image's id. Copy that value, then delete the test Decal.

## 3. Paste the ids

Open `src/shared/MetropolisAssets.luau` and paste each id between the quotes next to the matching file name:

```lua
	asphalt = "1234567890",
```

`"rbxassetid://1234567890"` and a roblox.com asset link also work. Anything that is not an asset id is
treated as "not uploaded". The code cannot tell a Decal id from an Image id, so check that yourself. Leave
the sizes in `Assets.Tiles` alone unless you want a pattern bigger or smaller.

## 4. Update the place file

1. **Close the place in Studio.** If it stays open, saving it later can overwrite the update.
2. From the `UniBrawl` folder run:

   ```powershell
   powershell -ExecutionPolicy Bypass -File tools/patch_place.ps1
   ```

   Add `-Check` to list what differs without writing anything. If you have Rojo, use
   `rojo build default.project.json -o UniBrawl.rbxlx` instead.
3. Open `UniBrawl.rbxlx` in Studio, press **Play** and enter Metropolis.
4. If the game is already live, publish it again from Studio. The script only changes the file on your PC.

## If a texture does not show

* The Output window may show a load error containing the id.
* Most likely causes: a Decal id instead of an Image id (step 2), moderation not finished, or the image
  belongs to a different account or group than the game.
* Nothing changed at all: run the script with `-Check` to see whether the place file was updated.
