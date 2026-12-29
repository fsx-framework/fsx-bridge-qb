-- SPDX-License-Identifier: Apache-2.0
-- The words players see: locales/<language>.lua, chosen with
-- `setr fsx_locale "<language>"`. English fills what is missing.

local words

local function read(language)
    local text = language:match('^[%w_%-]+$') and LoadResourceFile(GetCurrentResourceName(), 'locales/' .. language .. '.lua')
    local chunk = text and load(text, '@locales/' .. language .. '.lua', 't', {})
    local ok, list = pcall(chunk or function() end)
    return ok and type(list) == 'table' and list or {}
end

--- The text for `key` with `...` put in.
function L(key, ...)
    if not words then
        words = read('en')
        for k, v in pairs(read(GetConvar('fsx_locale', 'en'))) do words[k] = v end
    end
    local text = words[key] or key
    return select('#', ...) > 0 and text:format(...) or text
end
