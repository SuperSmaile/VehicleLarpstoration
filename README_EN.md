# Osta | Vehicle Larpstoration

The Soviet ZIS-5 truck and BTR-152 armored carrier for Osta: find a rusty wreck, rebuild it part by part and make it your car.

## What's inside
- **A ZIS-5 wreck** sometimes appears after you sleep, at a random spot of the dig field on the Pine map. If you do not
  find it within a few days, it is gone. Some parts are still on it, the rest are buried around it, some close and
  some far away and deeper. Find them with the metal detector and dig them up with the shovel. A few parts are not on
  the field at all: they turn up later, buried on other fields or for sale at the market.
- **Worn parts:** dug-up parts are rusty, and some are broken. A broken part has to be repaired at the game's repair
  table first; a rusty one can go on right away. The parts decide the truck's condition and price.
- **Sleeping restocks the fields**, just like in the base game: parts still lying on Pine get buried there again.
  Parts you took home stay where they are and are not duplicated.
- **Body parts:** two hood halves, radiator, headlamps, both fenders with running boards, bumper, six wheels.
- **An engine built from parts:** block, cylinder head, six spark plugs, manifold, carburetor, fuel pump, distributor, generator, starter, fan with water pump, oil filter, gearbox. Parts mount on the block, spark plugs go into the head, and the carburetor goes on the manifold.
- **The restored ZIS-5** becomes your car, like the game's own cars: drive it between locations and carry things in the bed.
- **A dropped tailgate with a ladder** so you can walk up into the bed.
- **A shovel rack** on the left side of the bed: drop a shovel next to the clamps and it hangs there. Take it back with E.
- **The BTR-152 armored carrier:** its wreck can turn up on Pine instead of a ZIS-5. It has its own body parts (six
  wheels, armored hood, radiator armor, bumper, four headlamps), and the engine is the same as the ZIS-5's, so engine
  parts fit both. Rebuilt, it becomes your car: open, with a tarp you can take off, or, on the stand, the AA version
  with the ZPTU-2 twin machine gun mount. Its doors open with R.

- **The handbook "Soviet Trucks"** is sold in the Estonian stores. Until a part is identified it shows as an unknown truck part
  and sells for a quarter of its price. With the book in your hands the names show; point the book at a part and press
  LMB: the game shows its details and that kind of part stays identified for good.

## How to use it
- Walk up to the wreck and press **F** to open its menu. It shows which parts are missing and offers these actions:
  - install the parts lying nearby;
  - hitch the wreck to your car and drive it home;
  - call a tow truck (250 EUR);
  - make it your car or a restored exhibit;
  - sell it.
- **Install a part:** hold it (E) and look at the wreck: a green outline shows where it goes, press **R**.
  The old way still works: put it on the ground next to the wreck (within 4 m) and press "Install parts lying nearby".
- **Remove a part:** with empty hands look at it and hold **R**. A part that carries others (the head with its spark
  plugs, the manifold with its carburetor) comes off after them.
- The ZIS-5 can become your car or an exhibit at home once every part is installed.
- **The stand:** at home, look at your ZIS-5 and hold **R** to put it on the stand in the yard (you drive another of
  your cars meanwhile). On the stand parts come off and go on the same way as on a wreck, and the menu (**F**) lets you
  change the body: cargo, fuel tanker, fire engine, AA gun, searchlight, field kitchen. Each body is bought once.
  "Make it my car" gives you the truck with the chosen body.

## Install
Extract the archive into the game folder, the one that contains the `Osta` folder (for example
`...\steamapps\common\Osta`), and replace files when asked. The mod works on its own, and UE4SS is included.

## With "LARP-Together" (co-op)
Compatible with **LARP-Together 1.2 or newer** (https://github.com/SuperSmaile/LARP-Together) (those versions carry a bridge for separate mods). The host keeps the
wrecks and parts, guests see the same state and can install parts too. **Every player in the session needs Vehicle
Larpstoration.** Install order does not matter: this archive does not touch the LARP-Together mod list.

## Uninstall
Delete `Osta\Binaries\Win64\ue4ss\Mods\ZIS5` and `Osta\Content\Paks\LogicMods\ZIS5Assets.*`.
ZIS-5 parts in the world will disappear. If your car is the ZIS-5, buy or pick another car before uninstalling.

## For modders: editing the assets
The Unreal side of the mod lives in `ue/`: `manifest.json` describes every mesh and blueprint in
`ZIS5Assets.pak`, and `ue/source/meshes` holds the meshes as `.glb`. Build it with
[Osta Mod Kit](https://github.com/SuperSmaile/OstaModKit):

```powershell
..\OstaModKit\sdk.ps1 build .
..\OstaModKit\sdk.ps1 install .
```

To add a vehicle, add its meshes and a blueprint with parent `PlayerCarParent` to the manifest,
then register its save id in `mod/ZIS5/zis5_assets.lua` (`A.vehicles`). Never renumber existing ids.
