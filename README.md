# VangPro 2

An unofficial Windows Vanguard simulator based on the Project Ignis EDOPro client and its modified duel engine. Private play beta 3, 30 December 2026.

**[Download the Windows build](https://github.com/edis300/vanguard-updates/raw/main/VangPro2-Windows.zip)** · [Source and build files](https://github.com/edis300/vanguard-updates/raw/main/VangPro2-Source.zip) · [Checksums](https://github.com/edis300/vanguard-updates/blob/main/SHA256SUMS.txt)

## First fight

1. Extract the entire Windows ZIP into its own writable folder. Keep the executable, engine and folders together. Open **vangpro2.exe**.
2. Select **Vanguard vs AI**, **00 Vanguard - Play against AI**, then **Start fight**. Try Standard with Brunhilde against Bastion. There are 12 examples across Standard, V Premium and Premium.
3. Select cards to replace or cancel to keep your hand. Click a hand unit and then a rear-guard circle to call it. Click your vanguard for skill actions. Right-click or cancel to advance.
4. The portable client draws text panels from the card database. It includes no card illustrations. Cards with incomplete effects may require **Resolve a skill manually**.

## Card pictures

Type the update code you were given into **Picture code** on the main menu and press Enter. You do this once. The code is kept in **config/vg-code.txt** on your computer. From then on, a card without a picture fetches it by itself while you look at cards in the editor or play, and keeps it in **pics** for offline use. The pictures come from GitHub, which receives your IP address and the picture number. No deck files are sent. The title of the main menu shows the progress, or **Wrong picture code** when the code does not fit.

Without a code, **Download card art as needed** still tries the card wiki, the official English card list and Deedee Atlas, but many cards have no picture there. Untick the box to stop all downloads. To use your own copies, put **ID.jpg** or **ID.png** in **expansions/pics**.

## Full effects

**Vanguard vs AI**, **LAN + AI** and the **Test fight** button in the deck editor run every card effect through the rules engine in the **vanguard-engine** folder. Keep that folder beside the game. Decks pick their format by themselves. Imaginary Gift Accel: the first circle appears left of the front row, the second on the right, and later ones are chosen from a small menu when you call a unit.

## Rules since beta 2

Standard automatically includes one Energy Generator. On the first ride it enters the crest zone, and the player going second gains three energy. At the start of each subsequent ride phase, charge three up to ten. Once per turn in the main phase, select your vanguard to spend seven energy and draw one card. Over Triggers now stay face-up in Removed after a check or when removed from the guardian circle.

## Private Steam fight

Both players need the same client and rules, separate Steam accounts and a compatible official 32-bit Steamworks **steam_api.dll** beside their own executable. Obtain the Windows x86 redistributable from the [Steamworks SDK](https://partner.steamgames.com/doc/sdk) if you have access. This build targets the flat API with SteamFriends v018, SteamUser v023 and SteamNetworkingMessages v002. The Steam library is excluded from these downloads. Solo play and LAN work independently of Steam.

1. Both players sign into Steam and select **Steam Online** in VangPro 2. This is a development test using Spacewar App ID 480. Steam can show Spacewar as your activity. Leave the guest on this screen.
2. The host chooses **Create private room**, then **Invite friend**. Select the online friend and choose **Send invite**. The guest chooses **Accept invitation** in VangPro 2.
3. Choose decks in the same format, then both press **Ready**. The host selects **Start**. Choose rock, paper or scissors to determine who gets to choose the first turn.
4. The host runs the duel. Stay connected throughout the fight. Create a new room if the connection ends. Use trusted opponents. The host's machine processes both decks and private choices.

Private play has been exercised with two local clients and a simulated Steam service. A live Steam invite and an entire online fight still need verification. For LAN, use the LAN menu on both computers.

## Updates

VangPro 2 checks this repository at launch. Wait for **Vanguard updates** under **Repositories** before joining. The game loads updated rules, card data, menu text and the rules engine (when the one in the feed is newer) from the local repository and keeps the bundled files available offline. Start with `vangpro2.exe -r` to skip fetching updates. For a new executable or core library, download and extract a fresh Windows ZIP. Keep your own decks in a separate backup.

Maintainers should commit compatible files in **script/**, **data/** and **engine/** together and update **version.txt** (and raise the number in **engine/version.txt** when the engine changes). The client runs Lua from that repository. Limit repository write access to trusted maintainers.

## Source and notices

The [corresponding source archive](https://github.com/edis300/vanguard-updates/raw/main/VangPro2-Source.zip) includes the modified native client, engine, dependency version lists, build projects, test code and build notes in `vanguard/release-info/BUILD.md`. Runtime scripts are provided as source with the Windows build. See LICENSE.txt, COPYING.txt and the notices folder for the AGPLv3, GPL and dependency notices. This is an independent modification. No endorsement by Project Ignis, Bushiroad or Valve is implied.
