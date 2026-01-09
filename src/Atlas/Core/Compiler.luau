local Compiler = {}
Compiler.__index = Compiler

export type CompilerType = typeof(setmetatable({} :: {
}, {} :: typeof(Compiler)))

function Compiler.New()
    local self = setmetatable({}, Compiler) :: CompilerType

    return self
end

return Compiler