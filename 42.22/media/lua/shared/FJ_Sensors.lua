--[[--------------------------------------------------------------------------
    Companion Jobs - 工作區掃描（樹木 / 血跡 / 容器 / 發電機 / 水源 / 水面 / 作物 / 覓食區）
    以友軍的工作區錨點為中心，結果按 NPC 快取數秒，避免每 tick 重複掃描。
--------------------------------------------------------------------------]]

FJ = FJ or {}
FJ.Scan = FJ.Scan or {}
FJ.Scan.cache = FJ.Scan.cache or {}

local S = FJ.Scan

function S.Clear()
    S.cache = {}
end

local function add(list, entry)
    list[#list + 1] = entry
end

local FORAGE_ZONES = { Forest = true, DeepForest = true, Vegitation = true, FarmLand = true }

function S.Square(sq, d)
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()

    if CCampfireSystem and CCampfireSystem.instance then
        local fire = CCampfireSystem.instance:getLuaObjectAt(x, y, z)
        if fire then add(d.fires, { x = x, y = y, z = z, fire = fire }) end
    end

    if sq:HasTree() then add(d.trees, { x = x, y = y, z = z }) end
    if sq:haveBlood() then add(d.blood, { x = x, y = y, z = z }) end

    if sq.getDeadBody then
        local body = sq:getDeadBody()
        if body then add(d.corpses, { x = x, y = y, z = z }) end
    end

    local objs = sq:getObjects()
    local waterTile = false
    for i = 0, objs:size() - 1 do
        local o = objs:get(i)

        if instanceof(o, "IsoGenerator") then
            add(d.generators, { x = x, y = y, z = z, gen = o })
        end

        local cont = o:getContainer()
        if cont then
            local count = 0
            if cont.getItems then
                local ok, items = pcall(function() return cont:getItems() end)
                if ok and items then count = items:size() end
            end
            add(d.containers, { x = x, y = y, z = z, obj = o, cont = cont, count = count })
            if cont.getItemCountFromTypeRecurse then
                local ok, amount = pcall(function() return cont:getItemCountFromTypeRecurse("Base.Fertilizer") end)
                if ok and (tonumber(amount) or 0) > 0 then
                    add(d.fertilizers, { x = x, y = y, z = z, obj = o, cont = cont })
                end
            end
        end

        if o.getFluidAmount then
            local amt = o:getFluidAmount()
            if amt and amt > 0 then
                add(d.sources, { x = x, y = y, z = z, obj = o, amount = amt })
            end
        end

        local props = o:getProperties()
        if props and props:has(IsoFlagType.water) then waterTile = true end
    end
    if waterTile then add(d.water, { x = x, y = y, z = z }) end

    if CFarmingSystem and CFarmingSystem.instance then
        local plant = CFarmingSystem.instance:getLuaObjectOnSquare(sq)
        if plant and plant.state == "seeded" and (not plant.isAlive or plant:isAlive()) then
            add(d.plants, { x = x, y = y, z = z, plant = plant })
        end
    end
end

function S.Forage(d, hx, hy, hz)
    if not forageSystem or not forageSystem.getForageZoneAt then return end

    local function check(x, y)
        local zone = forageSystem.getForageZoneAt(x, y, 0)
        if zone and FORAGE_ZONES[zone.name] then
            d.forage = { x = x, y = y, z = hz, name = zone.name }
            return true
        end
        return false
    end

    if check(hx, hy) then return end
    for r = 6, 24, 6 do
        for i = 0, 7 do
            local ang = i * math.pi / 4
            if check(hx + math.floor(math.cos(ang) * r), hy + math.floor(math.sin(ang) * r)) then
                return
            end
        end
    end
end

function S.Build(bandit, home)
    local d = {
        trees = {}, blood = {}, corpses = {}, containers = {}, generators = {},
        water = {}, sources = {}, plants = {}, fertilizers = {}, fires = {}, forage = nil, home = home,
    }

    local hx = home and home.x or math.floor(bandit:getX())
    local hy = home and home.y or math.floor(bandit:getY())
    local hz = home and home.z or bandit:getZ()

    local R = FJ.SCAN_RADIUS
    local cell = getCell()
    if not cell then return d end

    for z = hz, hz + 1 do
        for x = hx - R, hx + R do
            for y = hy - R, hy + R do
                local sq = cell:getGridSquare(x, y, z)
                if sq then S.Square(sq, d) end
            end
        end
    end

    S.Forage(d, hx, hy, hz)
    return d
end

--- 取（並按需重建）某 NPC 的掃描結果
function S.Get(bandit)
    local fj = FJ.Get(bandit)
    if not fj then return nil end

    local id = BanditUtils.GetZombieID(bandit)
    local now = FJ.Now()
    local home = fj.home
    local hk = "nohome"
    if home then hk = home.x .. "|" .. home.y .. "|" .. home.z end

    local cache = S.cache[id]
    if cache and cache.t and (now - cache.t) < FJ.SCAN_TTL and cache.hk == hk then
        return cache.data
    end

    local ok, data = pcall(S.Build, bandit, home)
    if not ok then
        FJ.Log("scan error: " .. tostring(data))
        S.cache[id] = { t = now, hk = hk, data = cache and cache.hk == hk and cache.data or nil }
        return S.cache[id].data
    end

    S.cache[id] = { t = now, hk = hk, data = data }
    return data
end

--- 工作區內離錨點最近的容器（優先空容器，用於“拾荒搬運”存放）
function S.Storage(data, home)
    if not home then return nil end
    local bestEmpty, bestEmptyD = nil, 9
    local bestAny, bestAnyD = nil, 9
    for _, entry in ipairs(data.containers or {}) do
        local d = FJ.Dist(entry.x + 0.5, entry.y + 0.5, home.x + 0.5, home.y + 0.5)
        if d <= bestAnyD then bestAny, bestAnyD = entry, d end
        if (entry.count or 0) == 0 and d <= bestEmptyD then bestEmpty, bestEmptyD = entry, d end
    end
    return bestEmpty or bestAny
end
