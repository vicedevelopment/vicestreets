# vicestreets
## Vice Streets

Vice Development’s standalone single-player RP prototype. Walk Palm Pier, offer fictional prisms or wait for a request, then check your character’s reputation on the phone.

![Vice Streets at Palm Pier in Chrome](preview.png)

### Play offline

Open **Vice Streets.html** from the working copy in Chrome. The file contains the scene, controls and simulation. No server, editor, game installation or framework is required.

- Press **E** or tap **Start shift** inside the highlighted corner. Press again to offer a prism, or wait three seconds for an NPC request and accept it with the same button.
- Use **A / D**, arrow keys or the on-screen arrows to walk. Leaving the corner, travelling or pressing **Esc** ends the shift. **Next corner** cycles through all five locations, including locked ones.
- Open **P / Phone** to switch between Aman and Rico, inspect progress, or see badge and corner unlocks. Switching ends the current shift. Use one tab. Local file storage varies by browser and path. If storage is unavailable, progress lasts only in memory.
- Each shift allows eight attempts. An accepted handover consumes one prism and awards 45 credits and 25 XP. Refusals remain possible at every level. Refill empty demo stock with the prompt inside an eligible corner.

### Build and test

From this directory with Node 24 or newer (tested on 26.15.0), run the following commands.

~~~sh
node build.mjs
node --test core.test.mjs
~~~

The build strips TypeScript annotations without static type checking and combines core.ts, scene.js and play.js into shell.html to generate Vice Streets.html. Rebuild after source edits. The seeded suite covers zone boundaries, sessions, invalid and repeated requests, cooldowns, both initiation modes, rewards, refusals, caps and profile progression.

Optional browser check with Chrome and Playwright available to Node through local modules or NODE_PATH — run **node smoke.cjs**. This opens the built file in isolated desktop and touch-sized contexts and refreshes preview.png.

### Configuration and adapter boundary

Edit rules in core.ts for the item ID, stock, rewards, cooldown in milliseconds, attempt limit, refusal and mock RP event probabilities, cumulative XP thresholds, badges and zone bounds. Keep thresholds ascending from zero, four levels per tier and five tiers. Zone coordinates are inclusive horizontal pixels in consecutive 640-unit street scenes. Tier indices start at zero.

The game factory accepts a character, Inventory adapter, monotonic millisecond clock, random source and optional rules. The adapter loads a profile by character and item and commits the entire updated profile synchronously. The browser adapter in play.js trusts local storage. Interaction IDs prevent repeats within one running instance only.

For a future documented, authorized multiplayer platform, authenticate character ownership and keep movement checks, session state, limits, random outcomes and configuration on the server. Issue durable unique interaction IDs. Atomically record each result with its inventory debit, XP and credits under a unique character and interaction key. Return the stored result on retries. Sync versioned snapshots after commits and reconnects, expire stale sessions and publish authorized RP events only after commit.

Story and co-op are placeholders. The RP alert is a simulated signal only. There is no multiplayer service, police integration or connection to GTA VI or any launcher.

### Single-player integration status

The portable gameplay script is core.ts. The browser is an optional test harness. Neither automated suite validates execution inside a game.

A supported host must document script loading and lifecycle, character identity and saves, position and zone mapping, input prompts, NPC identity and proximity, interaction events and animation playback. A future adapter would pass trusted positions to move, call start on activation, map a validated nearby encounter to invite and resolve once, then call stop on unload or character change. No native bindings are assumed.
