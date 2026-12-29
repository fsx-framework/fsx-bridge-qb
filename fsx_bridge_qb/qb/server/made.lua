-- SPDX-License-Identifier: Apache-2.0
-- Jobs and gangs that scripts make while the server runs (AddJob, AddGang)
-- and that fsx.toml does not have. The bridge keeps with the character who
-- is in one. The core knows nothing of it: no salary and no account.

Made = {}

--- Where it is kept in the metadata: { name, grade, duty }, or false.
Made.KEYS = { job = 'made_job', gang = 'made_gang' }
local LISTS = { job = 'Jobs', gang = 'Gangs' }

--- What a script said of the job or gang `name`, while fsx.toml lacks it.
function Made.entry(what, name)
    local added = Owner.added[LISTS[what]]
    return added and name and not Catalog.groups[name] and added[name] or nil
end

--- The grade `level` of an entry, else its lowest one, like in QB.
local function gradeOf(entry, level)
    local grades, lowest = type(entry.grades) == 'table' and entry.grades or {}, nil
    local found = grades[tostring(level)] or grades[level]
    if type(found) == 'table' then return level, found end
    for key, grade in pairs(grades) do
        key = Util.int(key)
        if key and type(grade) == 'table' and (not lowest or key < lowest) then lowest, found = key, grade end
    end
    return lowest or 0, found or {}
end

--- What to keep for somebody who gets the job or gang.
function Made.kept(what, name, grade)
    local entry = Made.entry(what, name)
    return { name = name, grade = (gradeOf(entry, Util.int(grade) or 0)), duty = entry.defaultDuty == true }
end

--- It as scripts read it in PlayerData, or nil.
function Made.view(what, kept)
    local entry = kept and Made.entry(what, kept.name)
    if not entry then return nil end
    local level, grade = gradeOf(entry, kept.grade)
    local boss = grade.isboss == true
    local out = { name = kept.name, label = entry.label or kept.name, isboss = boss, grade = { name = grade.name or 'none', level = level, isboss = boss } }
    if what == 'job' then
        out.payment = tonumber(grade.payment) or 0
        out.grade.payment, out.type, out.onduty = out.payment, entry.type or 'none', kept.duty == true
    end
    return out
end

--- The one that the player is in, or nil.
function Made.of(st, what) return Made.view(what, st.meta[Made.KEYS[what]]) end

local function keep(st, what, kept)
    Players.setMeta(st, Made.KEYS[what], kept)
    Players.forget(st, 'groups')
    Players.announce(st, { 'groups' })
end

--- Put the player in it. With Config.OneJob they leave the one in the core.
function Made.join(st, what, kind, name, grade)
    if not Acts.allowed('joining') or not Players.isCurrent(st) then return false end
    keep(st, what, Made.kept(what, name, grade))
    if Config.OneJob then Acts.setPrimary(st, kind, nil) end
    return true
end

function Made.leave(st, what)
    if st.meta[Made.KEYS[what]] then keep(st, what, false) end
end

--- Scripts added jobs or gangs: who is in one of them is in it again.
function Made.added(list, entries)
    for what, name in pairs(LISTS) do
        for _, st in ipairs(name == list and Players.all() or {}) do
            local kept = st.meta[Made.KEYS[what]]
            if kept and entries[kept.name] then
                Players.forget(st, 'groups')
                Players.announce(st, { 'groups' })
            end
        end
    end
end

--- The owner has put it into fsx.toml since: the character gets it there.
function Made.arrive(st)
    for what, set in pairs({ job = Act.SetJob, gang = Act.SetGang }) do
        local kept = st.meta[Made.KEYS[what]]
        if kept and Catalog.groups[kept.name] then set(st, kept.name, kept.grade) end
    end
end

-- ------------------------------------------------------------ beside the groups of the core

local groups, setDuty = Acts.groups, Acts.setDuty

function Acts.groups(st)
    local out = groups(st)
    for what in pairs(LISTS) do
        local mine = Made.of(st, what)
        if mine then out[mine.name] = mine.grade.level end
    end
    return out
end

function Acts.setDuty(st, on)
    local kept = Made.of(st, 'job') and st.meta[Made.KEYS.job]
    if not kept then return setDuty(st, on) end
    keep(st, 'job', { name = kept.name, grade = kept.grade, duty = on == true })
end
