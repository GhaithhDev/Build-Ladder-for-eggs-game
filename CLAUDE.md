# CLAUDE.md

## UI: prebuilt assets, not runtime-built

Build UI (BillboardGuis, ScreenGui frames, popups, overhead labels) as a
prebuilt template in Studio under `ReplicatedStorage.Shared.Assets` (world
billboards go in `Assets.BillBoards`), and have scripts only `:Clone()` it and
fill in the dynamic parts: text, size, position, adornee. Don't construct the
visuals with `Instance.new` in code. Templates can then be restyled in Studio
without touching scripts. `AnimalStatsGui` and `HappyBubbleGui` are the pattern
to follow.

`Assets` lives only in the place file (Rojo maps `src/shared` onto
`ReplicatedStorage.Shared` with `$ignoreUnknownInstances`), so a template
created through the Studio MCP must be saved in Studio to persist. Say so when
handing over.

## Code structure: small modules, small functions

- When a service grows big or does several jobs, split it into modules in a
  folder next to it (`Server/<System>/<Name>/`), and keep the original service
  as a thin facade so existing `require` paths and call sites don't change.
- `init.server.luau` requires every ModuleScript under `src/server`, registers
  it in `Services` by Name and calls its `Start(Services)`. So module names must
  be unique (prefix them, e.g. `AreaAnimal…`), and a module takes its injected
  services in its own `Start`. Arrange modules so requires go one way; break a
  cycle with an event (e.g. `ProximityPromptService.PromptTriggered`), not a
  forward-declared callback.
- One job per function. A function doing several steps should read as a short
  list of calls to small, well-named helpers.
- Don't repeat yourself. Before writing a helper, search `Shared/Packages`
  (`ModelUtils`, `InstanceUtils`, `PartUtils`…) and the other services. If what
  you need is a local function in another service, move it to a shared package
  and use it from both places instead of copying it.
