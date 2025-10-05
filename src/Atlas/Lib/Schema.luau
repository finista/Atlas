--!strict

local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")

local isDevelopment = RunService:IsStudio()

export type SchemaError = {
    field: string,
    msg: string,
}

export type SchemaValidator<T> = (payload: any) -> (T?, { SchemaError }?)

export type DescriptorKind =
    "string"
    | "number"
    | "boolean"
    | "table"
    | "list"
    | "schema"
    | "enum"
    | "union"
    | "computed"

export type SchemaDescriptor = {
    _schemaTag: true,
    kind: DescriptorKind,
    optional: boolean,
    defaultValue: any?,
    pattern: string?,
    min: number?,
    max: number?,
    minLength: number?,
    maxLength: number?,
    element: SchemaDescriptor?,
    validator: SchemaValidator<any>?,
    coerce: boolean?,
    enumValues: { any }?,
    enumLookup: { [any]: boolean }?,
    unionOptions: { SchemaDescriptor }?,
    computedFn: (({ [string]: any }) -> any)?,
}

export type SchemaFieldInput = SchemaDescriptor | SchemaValidator<any> | string
export type SchemaDef = { [string]: SchemaFieldInput }

export type StringOptions = {
    pattern: string?,
    default: string?,
    coerce: boolean?,
}

export type NumberOptions = {
    min: number?,
    max: number?,
    default: number?,
    coerce: boolean?,
}

export type BooleanOptions = {
    default: boolean?,
    coerce: boolean?,
}

export type TableOptions = {}

export type ListOptions = {
    minLength: number?,
    maxLength: number?,
    default: { any }?,
}

export type EnumValues = { string | number }

export type BaseOptions = {
    strict: boolean?,
    typeShape: { [string]: string }?,
}

export type SchemaModule = {
    Base: <T>(name: string, def: SchemaDef, opts: BaseOptions?) -> SchemaValidator<T>,
    string: (opts: StringOptions?) -> SchemaDescriptor,
    number: (opts: NumberOptions?) -> SchemaDescriptor,
    boolean: (opts: BooleanOptions?) -> SchemaDescriptor,
    table: (opts: TableOptions?) -> SchemaDescriptor,
    optional: (schema: SchemaFieldInput) -> SchemaDescriptor,
    list: (schema: SchemaFieldInput, opts: ListOptions?) -> SchemaDescriptor,
    enum: (values: EnumValues) -> SchemaDescriptor,
    union: (schemas: { SchemaFieldInput }) -> SchemaDescriptor,
    computed: (fn: (validated: { [string]: any }) -> any) -> SchemaDescriptor,
}

local Schema = {} :: SchemaModule

local schemaNames = setmetatable({}, { __mode = "k" })
local validatorMetadata = setmetatable({}, { __mode = "k" })

local ModelMethods = {}

local MODEL_METATABLE = {
    __index = function(tbl: { [string]: any }, key: string)
        local method = ModelMethods[key]
        if method then
            return method
        end
        return rawget(tbl, key)
    end,
    __tostring = function(tbl: { [string]: any })
        local schemaName = schemaNames[tbl] or "SchemaModel"
        local ok, encoded = pcall(function()
            return HttpService:JSONEncode(ModelMethods.dict(tbl))
        end)
        if ok then
            return string.format("%s(%s)", schemaName, encoded)
        end
        return schemaName
    end,
}

local function cloneDefault(value: any): any
    if typeof(value) == "table" then
        local copy = {}
        for key, innerValue in pairs(value) do
            copy[key] = cloneDefault(innerValue)
        end
        return copy
    end

    return value
end

type DescriptorProps = {
    optional: boolean?,
    defaultValue: any?,
    pattern: string?,
    min: number?,
    max: number?,
    minLength: number?,
    maxLength: number?,
    element: SchemaDescriptor?,
    validator: SchemaValidator<any>?,
    coerce: boolean?,
    enumValues: { any }?,
    enumLookup: { [any]: boolean }?,
    unionOptions: { SchemaDescriptor }?,
    computedFn: (({ [string]: any }) -> any)?,
}

local function newDescriptor(kind: DescriptorKind, props: DescriptorProps?): SchemaDescriptor
    local descriptor: SchemaDescriptor = {
        _schemaTag = true,
        kind = kind,
        optional = false,
        defaultValue = nil,
        pattern = nil,
        min = nil,
        max = nil,
        minLength = nil,
        maxLength = nil,
        element = nil,
        validator = nil,
        coerce = nil,
        enumValues = nil,
        enumLookup = nil,
        unionOptions = nil,
        computedFn = nil,
    }

    if props then
        if props.optional ~= nil then
            descriptor.optional = props.optional
        end
        if props.defaultValue ~= nil then
            descriptor.defaultValue = props.defaultValue
        end
        descriptor.pattern = props.pattern
        descriptor.min = props.min
        descriptor.max = props.max
        descriptor.minLength = props.minLength
        descriptor.maxLength = props.maxLength
        descriptor.element = props.element
        descriptor.validator = props.validator
        descriptor.coerce = props.coerce
        descriptor.enumValues = props.enumValues
        descriptor.enumLookup = props.enumLookup
        descriptor.unionOptions = props.unionOptions
        descriptor.computedFn = props.computedFn
    end

    return descriptor
end

local function cloneDescriptor(descriptor: SchemaDescriptor): SchemaDescriptor
    local enumValuesCopy = nil
    local enumLookupCopy = nil
    if descriptor.enumValues then
        enumValuesCopy = {}
        enumLookupCopy = {}
        for _, enumValue in ipairs(descriptor.enumValues) do
            table.insert(enumValuesCopy, enumValue)
            enumLookupCopy[enumValue] = true
        end
    end

    local unionOptionsCopy = nil
    if descriptor.unionOptions then
        unionOptionsCopy = {}
        for index, option in ipairs(descriptor.unionOptions) do
            unionOptionsCopy[index] = cloneDescriptor(option)
        end
    end

    return newDescriptor(descriptor.kind, {
        optional = descriptor.optional,
        defaultValue = descriptor.defaultValue and cloneDefault(descriptor.defaultValue) or nil,
        pattern = descriptor.pattern,
        min = descriptor.min,
        max = descriptor.max,
        minLength = descriptor.minLength,
        maxLength = descriptor.maxLength,
        element = descriptor.element and cloneDescriptor(descriptor.element) or nil,
        validator = descriptor.validator,
        coerce = descriptor.coerce,
        enumValues = enumValuesCopy,
        enumLookup = enumLookupCopy,
        unionOptions = unionOptionsCopy,
        computedFn = descriptor.computedFn,
    })
end

local function primitiveDescriptorFromString(name: string): SchemaDescriptor?
    if name == "string" then
        return newDescriptor("string", nil)
    elseif name == "number" then
        return newDescriptor("number", nil)
    elseif name == "boolean" then
        return newDescriptor("boolean", nil)
    elseif name == "table" then
        return newDescriptor("table", nil)
    end

    return nil
end

local function ensureDescriptor(fieldSpec: SchemaFieldInput, fieldName: string?): SchemaDescriptor
    local specType = typeof(fieldSpec)

    if specType == "table" then
        local asDescriptor = fieldSpec :: SchemaDescriptor
        if asDescriptor._schemaTag then
            return cloneDescriptor(asDescriptor)
        end

        error(string.format("[Schema] Field %s is not a valid schema descriptor table", fieldName or "<unknown>"))
    elseif specType == "function" then
        local validator = fieldSpec :: SchemaValidator<any>
        return newDescriptor("schema", {
            validator = validator,
        })
    elseif specType == "string" then
        local primitiveDescriptor = primitiveDescriptorFromString(fieldSpec :: string)
        if primitiveDescriptor then
            return primitiveDescriptor
        end

        error(string.format("[Schema] Unknown primitive type '%s' for field %s", fieldSpec :: string, fieldName or "<unknown>"))
    end

    error(string.format("[Schema] Unsupported schema field type '%s' for field %s", specType, fieldName or "<unknown>"))
end

local function appendPath(basePath: string, addition: string): string
    if addition == "" then
        return basePath
    end

    if basePath == "" then
        return addition
    end

    if string.sub(addition, 1, 1) == "[" then
        return basePath .. addition
    end

    return basePath .. "." .. addition
end

local function mergeErrors(target: { SchemaError }, source: { SchemaError })
    for _, err in ipairs(source) do
        table.insert(target, err)
    end
end

local function attemptStringCoercion(value: any): (string?, boolean)
    local valueType = typeof(value)
    if valueType == "string" then
        return value, true
    elseif valueType == "number" or valueType == "boolean" then
        return tostring(value), true
    end

    return nil, false
end

local function attemptNumberCoercion(value: any): (number?, boolean)
    local valueType = typeof(value)
    if valueType == "number" then
        return value, true
    elseif valueType == "string" then
        local num = tonumber(value)
        if num ~= nil then
            return num, true
        end
    elseif valueType == "boolean" then
        if value then
            return 1, true
        else
            return 0, true
        end
    end

    return nil, false
end

local function attemptBooleanCoercion(value: any): (boolean?, boolean)
    local valueType = typeof(value)
    if valueType == "boolean" then
        return value, true
    elseif valueType == "number" then
        return value ~= 0, true
    elseif valueType == "string" then
        local lowered = string.lower(value)
        if lowered == "true" or lowered == "1" then
            return true, true
        elseif lowered == "false" or lowered == "0" then
            return false, true
        end
        return string.len(value) > 0, true
    elseif valueType == "nil" then
        return false, true
    end

    return nil, false
end

local function validateDescriptorValue(
    descriptor: SchemaDescriptor,
    value: any,
    path: string,
    strict: boolean
): (any?, { SchemaError })
    local errors: { SchemaError } = {}
    local allowCoerce = not strict and (descriptor.coerce == nil or descriptor.coerce)

    if descriptor.kind == "string" then
        if typeof(value) ~= "string" then
            if allowCoerce then
                local coerced, ok = attemptStringCoercion(value)
                if ok then
                    value = coerced
                else
                    table.insert(errors, {
                        field = path,
                        msg = string.format("Expected string, got %s", typeof(value)),
                    })
                    return nil, errors
                end
            else
                table.insert(errors, {
                    field = path,
                    msg = string.format("Expected string, got %s", typeof(value)),
                })
                return nil, errors
            end
        end

        if descriptor.pattern and not string.match(value :: string, descriptor.pattern) then
            table.insert(errors, {
                field = path,
                msg = string.format("String does not match pattern %s", descriptor.pattern),
            })
        end

        return value, errors
    elseif descriptor.kind == "number" then
        if typeof(value) ~= "number" then
            if allowCoerce then
                local coerced, ok = attemptNumberCoercion(value)
                if ok and coerced ~= nil then
                    value = coerced
                else
                    table.insert(errors, {
                        field = path,
                        msg = string.format("Expected number, got %s", typeof(value)),
                    })
                    return nil, errors
                end
            else
                table.insert(errors, {
                    field = path,
                    msg = string.format("Expected number, got %s", typeof(value)),
                })
                return nil, errors
            end
        end

        local numericValue = value :: number
        if descriptor.min ~= nil and numericValue < descriptor.min then
            table.insert(errors, {
                field = path,
                msg = string.format("Value %s < min %s", tostring(numericValue), tostring(descriptor.min)),
            })
        end

        if descriptor.max ~= nil and numericValue > descriptor.max then
            table.insert(errors, {
                field = path,
                msg = string.format("Value %s > max %s", tostring(numericValue), tostring(descriptor.max)),
            })
        end

        return numericValue, errors
    elseif descriptor.kind == "boolean" then
        if typeof(value) ~= "boolean" then
            if allowCoerce then
                local coerced, ok = attemptBooleanCoercion(value)
                if ok and coerced ~= nil then
                    value = coerced
                else
                    table.insert(errors, {
                        field = path,
                        msg = string.format("Expected boolean, got %s", typeof(value)),
                    })
                    return nil, errors
                end
            else
                table.insert(errors, {
                    field = path,
                    msg = string.format("Expected boolean, got %s", typeof(value)),
                })
                return nil, errors
            end
        end

        return value, errors
    elseif descriptor.kind == "table" then
        if typeof(value) ~= "table" then
            table.insert(errors, {
                field = path,
                msg = string.format("Expected table, got %s", typeof(value)),
            })
            return nil, errors
        end

        return value, errors
    elseif descriptor.kind == "list" then
        if typeof(value) ~= "table" then
            table.insert(errors, {
                field = path,
                msg = string.format("Expected list (table), got %s", typeof(value)),
            })
            return nil, errors
        end

        local validatedList = {}
        local length = #value

        if descriptor.minLength ~= nil and length < descriptor.minLength then
            table.insert(errors, {
                field = path,
                msg = string.format("List length %d < min %d", length, descriptor.minLength),
            })
        end

        if descriptor.maxLength ~= nil and length > descriptor.maxLength then
            table.insert(errors, {
                field = path,
                msg = string.format("List length %d > max %d", length, descriptor.maxLength),
            })
        end

        if not descriptor.element then
            table.insert(errors, {
                field = path,
                msg = "List descriptor missing element schema",
            })
            return nil, errors
        end

        for index = 1, length do
            local itemPath = string.format("%s[%d]", path, index)
            local validatedValue, elementErrors = validateDescriptorValue(descriptor.element, value[index], itemPath, strict)
            if #elementErrors > 0 then
                mergeErrors(errors, elementErrors)
            end
            validatedList[index] = validatedValue
        end

        return validatedList, errors
    elseif descriptor.kind == "enum" then
        if not descriptor.enumLookup then
            table.insert(errors, {
                field = path,
                msg = "Enum descriptor missing values",
            })
            return nil, errors
        end

        if not descriptor.enumLookup[value] then
            local values = descriptor.enumValues or {}
            table.insert(errors, {
                field = path,
                msg = string.format(
                    "Value %s is not a member of enum {%s}",
                    tostring(value),
                    table.concat(values, ", ")
                ),
            })
            return nil, errors
        end

        return value, errors
    elseif descriptor.kind == "union" then
        if not descriptor.unionOptions or #descriptor.unionOptions == 0 then
            table.insert(errors, {
                field = path,
                msg = "Union descriptor has no options",
            })
            return nil, errors
        end

        local bestErrors: { SchemaError }? = nil
        for _, option in ipairs(descriptor.unionOptions) do
            local candidate, optionErrors = validateDescriptorValue(option, value, path, strict)
            if #optionErrors == 0 then
                return candidate, {}
            end

            if not bestErrors or #optionErrors < #bestErrors then
                bestErrors = optionErrors
            end
        end

        if bestErrors then
            mergeErrors(errors, bestErrors)
        else
            table.insert(errors, {
                field = path,
                msg = "Value did not match any union option",
            })
        end

        return nil, errors
    elseif descriptor.kind == "schema" then
        local validator = descriptor.validator
        if not validator then
            table.insert(errors, {
                field = path,
                msg = "Nested schema is missing a validator",
            })
            return nil, errors
        end

        local nestedValue, nestedErrors = validator(value)
        if nestedErrors then
            for _, err in ipairs(nestedErrors) do
                table.insert(errors, {
                    field = appendPath(path, err.field),
                    msg = err.msg,
                })
            end
            return nil, errors
        end

        return nestedValue, errors
    elseif descriptor.kind == "computed" then
        return nil, errors
    end

    table.insert(errors, {
        field = path,
        msg = string.format("Unsupported descriptor kind %s", descriptor.kind),
    })

    return nil, errors
end

local function buildModelInstance(name: string, data: { [string]: any }): { [string]: any }
    local model = setmetatable(data, MODEL_METATABLE) :: any
    schemaNames[model] = name
    return model
end

function ModelMethods.dict(self: { [string]: any }): { [string]: any }
    return cloneDefault(self)
end

function ModelMethods.copy(self: { [string]: any }): { [string]: any }
    local schemaName = schemaNames[self] or "SchemaModel"
    local clone = ModelMethods.dict(self)
    return buildModelInstance(schemaName, clone)
end

function ModelMethods.json(self: { [string]: any }): string
    local ok, encoded = pcall(function()
        return HttpService:JSONEncode(ModelMethods.dict(self))
    end)
    if ok then
        return encoded
    end
    error(string.format("Failed to encode %s to JSON: %s", schemaNames[self] or "SchemaModel", tostring(encoded)))
end

local function descriptorShape(descriptor: SchemaDescriptor): string
    local base: string
    if descriptor.kind == "string" then
        base = "string"
    elseif descriptor.kind == "number" then
        base = "number"
    elseif descriptor.kind == "boolean" then
        base = "boolean"
    elseif descriptor.kind == "table" then
        base = "table"
    elseif descriptor.kind == "list" then
        local elementShape = "any"
        if descriptor.element then
            elementShape = descriptorShape(descriptor.element)
        end
        base = string.format("list<%s>", elementShape)
    elseif descriptor.kind == "enum" then
        base = "enum"
    elseif descriptor.kind == "union" then
        local optionShapes = {}
        if descriptor.unionOptions then
            for index, option in ipairs(descriptor.unionOptions) do
                optionShapes[index] = descriptorShape(option)
            end
        end
        base = string.format("union<%s>", table.concat(optionShapes, " | "))
    elseif descriptor.kind == "schema" then
        base = "schema"
        local validator = descriptor.validator
        if validator then
            local meta = validatorMetadata[validator]
            if meta and meta.name then
                base = meta.name
            end
        end
    elseif descriptor.kind == "computed" then
        base = "computed"
    else
        base = "unknown"
    end

    if descriptor.optional then
        base ..= "?"
    end

    return base
end

local function devCheckTypeShape(name: string, normalized: { [string]: SchemaDescriptor }, typeShape: { [string]: string }?)
    if not isDevelopment then
        return
    end

    if not typeShape then
        return
    end

    for fieldName, descriptor in pairs(normalized) do
        local expected = descriptorShape(descriptor)
        local annotated = typeShape[fieldName]
        if not annotated then
            warn(string.format("[Schema] Type mismatch: field '%s' missing in type alias for schema %s (expected %s)", fieldName, name, expected))
        elseif annotated ~= expected then
            warn(string.format("[Schema] Type mismatch: field '%s' expected %s in type but schema defines %s", fieldName, annotated, expected))
        end
    end

    for fieldName in pairs(typeShape) do
        if not normalized[fieldName] then
            warn(string.format("[Schema] Type mismatch: field '%s' defined in type for schema %s but missing from schema", fieldName, name))
        end
    end
end

--[=[
    Creates a string descriptor with optional pattern, default value, and coercion control.
    @param opts StringOptions? -- Additional validation options
    @return SchemaDescriptor
]=]
function Schema.string(opts: StringOptions?): SchemaDescriptor
    opts = opts or {}
    assert(opts, "No opts")

    local shouldCoerce = opts.coerce
    if shouldCoerce == nil then
        shouldCoerce = true
    end

    return newDescriptor("string", {
        defaultValue = opts.default,
        pattern = opts.pattern,
        coerce = shouldCoerce,
    })
end

--[=[
    Creates a number descriptor with optional bounds, default value, and coercion control.
    @param opts NumberOptions? -- Range constraints
    @return SchemaDescriptor
]=]
function Schema.number(opts: NumberOptions?): SchemaDescriptor
    opts = opts or {}
    assert(opts, "No opts")

    local shouldCoerce = opts.coerce
    if shouldCoerce == nil then
        shouldCoerce = true
    end

    return newDescriptor("number", {
        defaultValue = opts.default,
        min = opts.min,
        max = opts.max,
        coerce = shouldCoerce,
    })
end

--[=[
    Creates a boolean descriptor with optional default value and coercion control.
    @param opts BooleanOptions? -- Default configuration
    @return SchemaDescriptor
]=]
function Schema.boolean(opts: BooleanOptions?): SchemaDescriptor
    opts = opts or {}
    assert(opts, "No opts")

    local shouldCoerce = opts.coerce
    if shouldCoerce == nil then
        shouldCoerce = true
    end

    return newDescriptor("boolean", {
        defaultValue = opts.default,
        coerce = shouldCoerce,
    })
end

--[=[
    Creates a table descriptor for arbitrary tables.
    @param opts TableOptions? -- Reserved for future use
    @return SchemaDescriptor
]=]
function Schema.table(opts: TableOptions?): SchemaDescriptor
    local _ = opts
    return newDescriptor("table", nil)
end

--[=[
    Marks a descriptor or validator as optional.
    @param schema SchemaFieldInput -- Descriptor or validator to wrap
    @return SchemaDescriptor
]=]
function Schema.optional(schema: SchemaFieldInput): SchemaDescriptor
    local descriptor = ensureDescriptor(schema, nil)
    local wrapped = cloneDescriptor(descriptor)
    wrapped.optional = true
    return wrapped
end

--[=[
    Creates a list descriptor for validating array-like tables.
    @param schema SchemaFieldInput -- Descriptor applied to each element
    @param opts ListOptions? -- Length constraints and default value
    @return SchemaDescriptor
]=]
function Schema.list(schema: SchemaFieldInput, opts: ListOptions?): SchemaDescriptor
    local elementDescriptor = ensureDescriptor(schema, nil)
    opts = opts or {}
    assert(opts, "No opts")

    return newDescriptor("list", {
        element = elementDescriptor,
        minLength = opts.minLength,
        maxLength = opts.maxLength,
        defaultValue = opts.default,
    })
end

--[=[
    Creates an enum descriptor that restricts values to the provided set.
    @param values EnumValues -- Allowed values for the field
    @return SchemaDescriptor
]=]
function Schema.enum(values: EnumValues): SchemaDescriptor
    if #values == 0 then
        error("[Schema] Enum requires at least one value")
    end

    local copy = {}
    local lookup = {}
    for index, value in ipairs(values) do
        copy[index] = value
        lookup[value] = true
    end

    return newDescriptor("enum", {
        enumValues = copy,
        enumLookup = lookup,
    })
end

--[=[
    Creates a union descriptor that succeeds when any schema in the set validates.
    @param schemas { SchemaFieldInput } -- Candidate descriptors
    @return SchemaDescriptor
]=]
function Schema.union(schemas: { SchemaFieldInput }): SchemaDescriptor
    if #schemas == 0 then
        error("[Schema] Union requires at least one schema")
    end

    local options = {}
    for index = 1, #schemas do
        options[index] = ensureDescriptor(schemas[index], string.format("union[%d]", index))
    end

    return newDescriptor("union", {
        unionOptions = options,
    })
end

--[=[
    Declares a computed field whose value is derived after validation.
    @param fn (validated: { [string]: any }) -> any -- Computation callback
    @return SchemaDescriptor
]=]
function Schema.computed(fn: (validated: { [string]: any }) -> any): SchemaDescriptor
    return newDescriptor("computed", {
        computedFn = fn,
    })
end

--[=[
    Constructs a typed validator function for the provided schema definition.
    @param name string -- Identifier for error context
    @param def SchemaDef -- Field definitions
    @param opts BaseOptions? -- Additional configuration (strict mode, type shape)
    @return SchemaValidator<T>
]=]
function Schema.Base<T>(name: string, def: SchemaDef, opts: BaseOptions?): SchemaValidator<T>
    local strict = false
    local typeShape = nil
    if opts then
        strict = opts.strict == true
        typeShape = opts.typeShape
    end

    local normalized: { [string]: SchemaDescriptor } = {}
    local computedFields = {}

    for fieldName, fieldSpec in pairs(def) do
        local descriptor = ensureDescriptor(fieldSpec, fieldName)
        normalized[fieldName] = descriptor
        if descriptor.kind == "computed" then
            table.insert(computedFields, { name = fieldName, descriptor = descriptor })
        end
    end

    devCheckTypeShape(name, normalized, typeShape)

    local function validator(payload: any): (T?, { SchemaError }?)
        local errors: { SchemaError } = {}

        if typeof(payload) ~= "table" then
            table.insert(errors, {
                field = "",
                msg = string.format("Expected table for schema %s, got %s", name, typeof(payload)),
            })
            return nil, errors
        end

        local result = {} :: { [string]: any }

        for fieldName, descriptor in pairs(normalized) do
            if descriptor.kind == "computed" then
                continue
            end

            local value = (payload :: any)[fieldName]

            if value == nil then
                if descriptor.defaultValue ~= nil then
                    result[fieldName] = cloneDefault(descriptor.defaultValue)
                elseif descriptor.optional then
                    result[fieldName] = nil
                else
                    table.insert(errors, {
                        field = fieldName,
                        msg = "Field is required",
                    })
                end

                continue
            end

            local validated, fieldErrors = validateDescriptorValue(descriptor, value, fieldName, strict)
            if #fieldErrors > 0 then
                mergeErrors(errors, fieldErrors)
            end
            result[fieldName] = validated
        end

        if #errors > 0 then
            return nil, errors
        end

        for _, entry in ipairs(computedFields) do
            local computeFn = entry.descriptor.computedFn
            if computeFn then
                local ok, computedValue = pcall(computeFn, result)
                if ok then
                    result[entry.name] = computedValue
                else
                    table.insert(errors, {
                        field = entry.name,
                        msg = string.format("Computed field error: %s", tostring(computedValue)),
                    })
                end
            end
        end

        if #errors > 0 then
            return nil, errors
        end

        local model = buildModelInstance(name, result) :: any
        local typedModel = model :: T
        return typedModel, nil
    end

    validatorMetadata[validator] = {
        name = name,
        normalized = normalized,
        strict = strict,
        typeShape = typeShape,
    }

    return validator
end

return Schema
