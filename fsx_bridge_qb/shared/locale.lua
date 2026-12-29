-- SPDX-License-Identifier: Apache-2.0
-- `@qb-core/shared/locale.lua` of QB scripts: the class behind Lang:t().
-- It also gives the script the short way to its players (link/).

Locale = {}
Locale.__index = Locale

--- `opts`: phrases, warnOnMissing (default true) and fallbackLang.
function Locale.new(_, opts)
    opts = opts or {}
    local self = setmetatable({ phrases = {}, warnOnMissing = opts.warnOnMissing ~= false, fallback = false }, Locale)
    if opts.fallbackLang then
        self.fallback = Locale:new({ phrases = opts.fallbackLang.phrases, warnOnMissing = false })
    end
    self:extend(opts.phrases or {})
    return self
end

--- Add phrases. Tables inside make keys with dots: `error.no_money`.
function Locale:extend(phrases, prefix)
    for key, phrase in pairs(phrases) do
        local full = prefix and (prefix .. '.' .. key) or key
        if type(phrase) == 'table' then self:extend(phrase, full) else self.phrases[full] = phrase end
    end
end

function Locale:clear() self.phrases = {} end

function Locale:replace(phrases)
    self:clear()
    self:extend(phrases or {})
end

--- Get the language, or set it.
function Locale:locale(name)
    if name then self.currentLocale = name end
    return self.currentLocale
end

--- The phrase for `key` with each `%{name}` put in.
function Locale:t(key, values)
    local phrase = self.phrases[key]
    if type(phrase) ~= 'string' then
        if self.warnOnMissing then print(('Missing phrase: "%s"'):format(tostring(key))) end
        return self.fallback and self.fallback:t(key, values) or key
    end
    if not values then return phrase end
    return (phrase:gsub('%%{([^}]*)}', function(name)
        local value = values[name]
        if value == nil then value = values[tonumber(name)] end
        if value ~= nil then return tostring(value) end
    end))
end

function Locale:has(key) return self.phrases[key] ~= nil end

--- Remove phrases: a key, or a table shaped like the ones they came from.
function Locale:delete(target, prefix)
    if type(target) == 'string' then
        self.phrases[target] = nil
        return
    end
    for key, phrase in pairs(target) do
        local full = prefix and (prefix .. '.' .. key) or key
        if type(phrase) == 'table' then self:delete(phrase, full) else self.phrases[full] = nil end
    end
end

-- without the bridge running the class above still works
pcall(function()
    local file = IsDuplicityVersion() and 'link/server.lua' or 'link/client.lua'
    local text = LoadResourceFile(exports['qb-core']:name(), file)
    if text then load(text, '@' .. file, 't', _ENV)() end
end)
