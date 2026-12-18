# Changelog

## 1.0.2

### Characters
- Up to **six characters**, each with its own level, skills, belt and body parts.
- The home chest and the shop are shared by all of them.
- The character screen shows your robot in its current parts and colours.

### Depth Maps
- Maps are shown as **cards**: art of the map's world and layout, its theme, its modifiers and its depth.
- A map keeps its layout, so the card shows the world you'll get.
- New loot: the **Map Modifier**. Drop it on a map to add a random modifier, up to 5 per map.
- The **Reroll Die** also rerolls a map's modifiers.
- The Map Table no longer changes size when you put a map down.

### Gems
- New art for all six gems: **Amethyst, Topaz, Emerald, Sapphire, Ruby and Diamond**. Amethyst replaces Citrine.
- Gems glint on the floor every few seconds.
- All gems are equally rare and worth 1250 each.
- The Transmuter's gem recipes are gone.

### Sockets
- Every body part has **4 sockets**. Drag a gem onto a part to socket it, and hover the part to see its sockets.
- What a gem does depends on the part it sits in:
  - **Arms:** part of every hit becomes the gem's element (Amethyst lightning, Ruby fire, Diamond frost, Emerald physical), 5% per gem.
  - **Legs:** movement (dash energy, dash time, dash distance, move speed, dash cooldown).
  - **Head:** Lightning Genius, Frost Genius or Fire skill levels.
  - **Core:** life steal, max life, resistances, life regen, energy regen or max energy.
- A gem's popup lists what it does in each kind of part. A part's popup lists what its gems add.
- Socketing is permanent. **Waypin + Key + the part** in the Transmuter destroys its gems and empties its sockets.

### Dash
- New stat: **Dash time**. It rolls on parts and comes from Rubies in the legs. Enough of it makes the dash nearly a teleport.
- The stats page shows your **Dash speed**.

### Paint
- **Right-click a body part** for a menu: Recolor (a colour picker), Plain (bare metal), Prefix colour (back to normal) or Destroy. Paint never changes stats, and the part's name keeps its prefix colour.

### Balance
- Monsters get tougher the deeper you go. Health grows faster, and **bites now hurt more** deeper down.
- **Dying costs XP**, but never a level: once the bar is empty, it stays empty.
- **Dying may shatter socketed gems** on your worn parts: 2% each, or 5% if your XP bar was already empty. Gems in parts in your belly or the chest are safe.

### Screen
- A dragged item is centred on the pointer.

## 1.0.1

### Lightning
The Lightning tab is open, with four new skills:
- **Lightning Strike:** a bolt drops from the sky onto the monster you click. Walls and trees don't block it.
- **Arc Fork:** an arc jumps to a monster, then splits in two to the nearest monsters, and splits again, until its jumps run out. Each point adds a jump.
- **Lightning Genius:** more lightning damage, cheaper lightning skills.
- **Riposte:** a ring of lightning crackles at your feet. Hits on you are weaker, and lightning arcs back at whoever hit you.

### Buffs
- **E** now casts your selected buff, and **Shift+Tab** changes it, the same way Tab changes your attack.
- The bottom bar shows Dash plus your selected buff.

### Depth Maps
- Monsters sometimes drop a **Depth Map**. Open it at home on the new **Map Table** to play one world at the map's depth, within 5 of where you found it.
- Each map has a theme, which names it ("Ember Depths Map"), and up to two modifiers. Modifiers only make a map harder, such as more monsters, extra bosses, faster monsters or monsters immune to an element, and most pay you back with more or better loot.
- A map always ends at home, through its waypoint, a Waypin or death. Your normal path down keeps its own depth.
- Right click a map to destroy it.

### Bespoke parts
- Bespoke parts now send up a beam of light in their own colour, so you can spot them from across the screen.
- They no longer pick up when you walk over them: click one to collect it.

### The Transmuter
- A new station at home with a 3 by 3 grid. Put items in and press Transmute.
- 3 small potions make a medium, 3 medium make a mega, and 3 of a gem make the next gem up.
- Shift+click moves a whole stack into the grid.

### Pink potions and a bigger belt
- New **pink potions** restore both life and energy.
- The belt has a fifth slot, on key **5**.

### Balance
- XP now comes only from kills, and scales with the monster's level. Bosses and tanks are worth much more. New depths and chests no longer give XP.
- Part stats grow more slowly with item level, so deep parts keep getting better for longer.
- Medium and mega potions start dropping deeper.
- New characters start with 2 Waypins and 2 keys on the belt.

### Screen and settings
- A cleaner screen: the XP bar sits under the belt, and the top left is empty.
- A small tray by the energy orb shows a skills icon when you have points to spend, and the Shop, Transmuter and Map Table when you're home.
- The minimap is now just the map, with the world's name and depth above it.
- New interface font, D-DIN.
- **Settings** lists every key, and you can rebind them. There's a master volume slider too.
- **Sort** now groups items sensibly: potions, travel, dice, gems, coins, parts, then maps.
- The stats page shows your current skill's level.

### Fixes
- Bosses and Veterans now have their names in the downloaded game, not just in testing.
- Fixed an error when a monster died just as its bite or shell hit you.

## 1.0.0

### New monster: the Crystal Bug
- A glassy bug with rainbow wings now roams alongside the spiders, and can lead a pack as a boss with its own bug minions.
- It gives off a soft glow, so you can spot it in the dark.

### Bosses, tanks and tougher monsters
- Bosses now have proper names, like "Venomous Crystal Bug of Shadows" or "Abyssal Steel Spider the Ravager".
- Tanks guard the way down more often, and can now come as Lieutenants or Veterans, in Steel or Gold, with names of their own.
- From depth 25, monsters can be almost immune to one or two elements: physical, cold, fire or lightning. The label under their name says which. They are slow to kill with that element, but drop extra loot.

### Robot jewellery
- New body slots: a **Cogpiece** beside the head and a **Sprocket** beside each arm.
- Both are rare drops with rolled stats, just like body parts.
- A Bespoke Cogpiece adds to all your resistances. A Bespoke Sprocket adds fire, cold or lightning damage.

### Dice
- **Reroll Die:** drop it on a body part to reroll its stats. The grade and item level stay the same.
- **Whippoorwill's Karma:** an extremely rare neon d20. It rerolls everything on a part, grade included, and sometimes rolls better than it should.
- Either die has a 1 in 20 chance to shatter the part, leaving it grey and useless. Roll with care.

### New stats
- Parts can roll added fire, cold or lightning damage, which adds to every attack.
- Frost Genius now boosts added cold damage too.

### Inventory and shop
- A new bronze look for the inventory, the home chest and the shop.
- Bigger body slots, with the belly underneath.
- A stats page opens beside your inventory (press **I**). It shows your level, damage and damage per second with your current weapon and skill level, plus your resistances and more.
- A **Sort** button tidies your belly and your stored parts.
- The home chest now has its own panel, and scrolls when it fills up.
- Smaller close buttons, and fewer labels in the way.

### Other changes
- The Home Widget is now the **Waypin**: same trip home, new look.
- Fixed getting stuck after dashing into a tree.
