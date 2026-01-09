local CompilationContext = {}
CompilationContext.__index = CompilationContext

export type CompilationContextType = typeof(setmetatable({} :: {
}, {} :: typeof(CompilationContext)))

function CompilationContext.New()
    local self = setmetatable({}, CompilationContext) :: CompilationContextType

    return self
end

return CompilationContext