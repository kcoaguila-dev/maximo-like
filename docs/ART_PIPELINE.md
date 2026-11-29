# ART_PIPELINE — Phase 3 proof (in-engine)

## Style lock
- Chunky PS2-era proportions: big head, boxy silhouette, flat-shaded faces (all kit/hero/enemy parts are boxes/prisms with flat materials — no smooth photoreal surfaces).
- Palette: bone white, grave stone grey, iron black, silver (metallic 0.7), gold (metallic 0.8), heart-boxers pink-red, rust accents.
- Strong value contrast: bright hero/enemy silhouettes against dark ground dressing (Pumpkin Jack lesson from the design brief).

## What Phase 3 ships
- **Hero:** one rig-less low-poly knight assembled from child meshes. Armor is *toggleable child sets* exactly as the brief specifies: `GoldSet`, `SilverSet`, `BoxersSet` (skin torso + heart boxers) under `BodyPivot/Visual`, switched by `armor_changed`; `ShieldMesh` hides when the shield breaks.
- **Crypt Skeleton:** bone-box rebuild (skull, ribs, limbs, rusty sword) replacing the capsule.
- **Boneguard:** oversized frontal shield slab visual matching its block mechanics.
- **Graveyard kit:** `gravestone.tscn` (breakable, in the `breakable` group), `dead_tree.tscn`, `iron_fence.tscn`, `stone_pillar.tscn` — modular, snap-friendly 0.9-2.0 m pieces.

## Honest scope note — what this is NOT
The brief's external pipeline (2D orthographics -> Meshy/Tripo -> Blender MCP -> AccuRig/Mixamo retarget) is **not** run here: none of those services are connected in this environment, and Mixamo/AccuRig accounts are Kazuo-side. This phase proves the *look, modular armor toggling, and kit assembly* in-engine with procedural low-poly parts. Swapping any part for a Meshy/Tripo mesh later is a mesh-resource change only — scenes, groups, and scripts do not change. Animation is likewise not part of this proof: the hero is unrigged, states are code-driven.
