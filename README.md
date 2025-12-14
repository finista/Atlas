<p align="center">
  <img src="assets/banner.png" alt="Banner" />
</p>

# Atlas

Dependency-aware service loader for Roblox experiences. Atlas compiles services, resolves their dependencies in batches, starts them in order, and ships a tiny logging + networking toolbox to monitor state.

## Features
- Service lifecycle with `Compile(context)` → `Start` → `Stop` → `OnFail`
- Dependency graph batching using `Depends` to control compile/start order
- Optional auto-discovery via CollectionService tags or folders
- Global network events for load progress and state changes
- Lightweight logger with sinks and timing helpers
- Ready-to-use typed service templates in `examples/`

## Install
1. Sync `src/Atlas` into `ReplicatedStorage/Atlas` (Rojo project already configured in `default.project.json`).
2. In Studio: `rojo serve` to live-sync or `rojo build -o Atlas.rbxlx` to build a place file.
3. Require the package: `local Atlas = require(ReplicatedStorage.Atlas)`.

## Quick start
```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Atlas = require(ReplicatedStorage:WaitForChild("Atlas"))

local engine = Atlas.Engine.New({
    environment = "dev",      -- "dev" | "prod", default "dev"
    serviceTag = "Service",   -- CollectionService tag for auto-registration
    maxLoadTime = 2,          -- seconds before slow Compile warning (default 1)
})

-- Register services (pick one or mix):
engine:registerServicesIn(ReplicatedStorage:WaitForChild("Services")) -- walks descendants
engine:registerTagged() -- uses serviceTag or override with engine:registerTagged("CustomTag")

engine:compileRegistered() -- validates, batches, and runs Compile(context) for each service
engine:startServices()     -- runs Start() in dependency order

local example = engine:waitForService("ExampleService")
example:DoSomething()
```

## Service contract
Each service module must return a table with these members:
- `Depends` `{string}?` — names of other services required to compile/start first.
- `Compile(context: ServiceCompileContext)` → `serviceInstance` — instantiate and return your service (must be a table with the same shape).
- `Start(self, ...)` — run-time initialization; called after dependencies compile.
- `Stop(self, ...)` — graceful shutdown.
- `OnFail()` — optional fallback when any lifecycle step errors.

**Compilation context** (passed to `Compile`):
- `atlas`, `serviceName`, `side` (`Client` | `Server` | `Studio`), `env` (`dev` | `prod`)
- `startTime`, `logger` (pre-namespaced for the service), `network`
- helpers: `getService(name)` returns a ready dependency or `nil`, `hasService(name)` checks readiness without yielding

Minimal typed service:
```luau
local Atlas = require(game:GetService("ReplicatedStorage").Atlas)
local Types = Atlas.Types

local service = {}
service.__index = service
service.Depends = { "DataService" }

export type Service = typeof(setmetatable({} :: {
}, {} :: typeof(service)))

function service.Compile(context: Types.ServiceCompileContext): Service
    local self = setmetatable({}, service)

    -- Example: context.logger:info("Compiling %s", context.serviceName)
    -- local dataService = context.getService("DataService")

    return self
end

function service.Start(self: Service) end
function service.Stop(self: Service) end
function service.OnFail() end

return service
```

## Loading services
- `registerServicesIn(container, checkDescendants?)` — require every ModuleScript in a folder (descendants by default).
- `registerTagged(tag?)` — require every ModuleScript tagged via CollectionService (defaults to `serviceTag` in config).
- `loadServiceModule(module)` — require a single ModuleScript and register it.
- `registerService(name, moduleTable)` — skip `require` when you already have the table.

## Lifecycle & dependency order
- `compileRegistered()` batches services so every dependency listed in `Depends` compiles first. Circular or missing deps are logged as errors.
- `startServices()` reuses the same batches to start services after compilation.
- Engine phase is exposed via `atlas:state` network event (`Boot`, `Loading`, `Running`, `Stopping`, `Stopped`).
- Load progress is emitted via `atlas:load-state` (`type = "compilation" | "startup"`, `current`, `total`, `meta`).

## Accessing services at runtime
- `waitForService(name, timeout?)` — yield until a compiled service is ready; returns the service table.
- `tryGetService(name)` — returns the service table if ready, otherwise `nil` without yielding.
- `stopService(name, cascade?)` — stops a running service and optionally stops dependents that list it in `Depends`.

## Developer tools
A simple developer console for service tracking (beta, may change in the future)
Module available at `Atlas.Atlas.InbuiltServices.DevConsole`

Minimal example of Atlas developer console installation
(Make sure that its registered on both **the server and the client**)
```luau
local Atlas = require(game.ReplicatedStorage:WaitForChild("Atlas"))
local engine = Atlas.Engine.New()

-- Use this to register the DevConsole Service
engine:loadServiceModule(Atlas.InbuiltServices.DevConsole)

engine:compileRegistered()
engine:startServices()
```

## Networking helper
Available as `Atlas.Networking` (returns a singleton per environment).
```luau
local net = Atlas.Networking.New()
net:RegisterNetwork("remoteEvent", "Ping")
net:BindToNetwork("Ping", function(player, message)
    print("Ping from", player, message)
end)
net:DispatchNetwork("Ping", "all", "hello")

-- Listen to loader signals
net:BindToNetwork("atlas:load-state", function(data)
    print(`{data.type}: {data.current}/{data.total}`, table.unpack(data.meta or {}))
end)
```
`RegisterNetwork` supports `remoteEvent`, `remoteFunction`, `bindableEvent`, `bindableFunction`, and `unreliableRemoteEvent`. Missing instances are queued until created, so Bind/Dispatch calls made early are replayed when the instance appears.

## Logging helper
```luau
local log = Atlas.Logging:For("Inventory")
log:setLevel("DEBUG") -- default is INFO
log:info("Loaded %d items", #items)
log:time("SaveInventory", function()
    -- expensive work
end)
```
Logs go to console by default; sinks can be added via `Logging.addSink`.

## Examples
- Plain service: `examples/ExampleService.luau`
- Typed service: `examples/ExampleTypedService.luau`
- Typed singleton: `examples/ExampleSingletonService.luau`

## Development notes
- Rojo project file: `default.project.json`
- Build place file: `rojo build -o Atlas.rbxlx`
- Live sync: `rojo serve`
