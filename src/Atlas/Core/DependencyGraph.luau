local DependencyGraph = {}
DependencyGraph.__index = DependencyGraph

export type GraphType = typeof(setmetatable({} :: {
}, {} :: typeof(DependencyGraph)))

function DependencyGraph.New()
    local self = setmetatable({}, DependencyGraph) :: GraphType

    return self
end

return DependencyGraph