-- UE4SS for Star Wars Zero Company v1.1.0-rc2.
-- Candidate validated statically on Steam build 25134257; runtime acceptance pending.
-- Read-only startup validation. No fixed runtime address, DLL change or disabled hook.
-- Generated from tools/signature_template.lua; both installed scripts are self-contained.
local label = "GUObjectArray"
local patterns = {"48 83 EC 28 48 8D 0D ?? ?? ?? ?? FF 15 ?? ?? ?? ?? BA A0 0F 00 00 48 8D 0D ?? ?? ?? ?? FF 15 ?? ?? ?? ?? 33 C0 48 8D 0D ?? ?? ?? ?? 48 89 05 ?? ?? ?? ?? 48 89 05 ?? ?? ?? ?? 48 89 05 ?? ?? ?? ?? 48 89 05 ?? ?? ?? ?? 48 89 05 ?? ?? ?? ?? 48 89 05 ?? ?? ?? ?? FF 15 ?? ?? ?? ?? BA A0 0F 00 00 48 8D 0D ?? ?? ?? ?? FF 15 ?? ?? ?? ?? 48 8D 05 ?? ?? ?? ?? C7 05 ?? ?? ?? ?? E8 03 00 00 48 8D 0D ?? ?? ?? ?? 48 89 05 ?? ?? ?? ?? C6 05 ?? ?? ?? ?? 01 48 83 C4 28 E9 ?? ?? ?? ??"}
local function validate_entry(_) return true end

local expected
local source = debug.getinfo(1, "S").source
local directory = source:match("^@(.+)[/\\][^/\\]+$")
local executable = directory and (directory .. "/../../SWZeroCompany.exe")

local function reject(message)
    error("[SWZC " .. label .. "] " .. message .. "; signature rejected", 0)
end

local function inspect(file)
    local length = assert(file:seek("end"))
    local function read(offset, count)
        if offset < 0 or count < 0 or offset + count > length then reject("invalid executable bounds") end
        assert(file:seek("set", offset))
        local bytes = file:read(count)
        if not bytes or #bytes ~= count then reject("short executable read") end
        return bytes
    end
    local function u16(offset) return string.unpack("<I2", read(offset, 2)) end
    local function u32(offset) return string.unpack("<I4", read(offset, 4)) end
    if length > 1024 * 1024 * 1024 or read(0, 2) ~= "MZ" then reject("unsupported executable") end
    local nt = u32(0x3c)
    if nt < 0x40 or nt > 0x100000 or read(nt, 4) ~= "PE\0\0" then reject("invalid PE header") end
    if u16(nt + 4) ~= 0x8664 then reject("expected Windows x64 executable") end
    local sections_count, optional_size = u16(nt + 6), u16(nt + 20)
    local optional = nt + 24
    if sections_count < 1 or sections_count > 96 or optional_size < 144 or u16(optional) ~= 0x20b then
        reject("unsupported PE layout")
    end
    local image_size, stamp = u32(optional + 56), u32(nt + 8)
    if u32(optional + 108) < 4 then reject("missing exception directory") end
    local exception_rva, exception_size = u32(optional + 136), u32(optional + 140)
    local sections = {}
    for i = 0, sections_count - 1 do
        local at = optional + optional_size + i * 40
        local section = {rva = u32(at + 12), size = u32(at + 16), offset = u32(at + 20), flags = u32(at + 36)}
        if section.offset + section.size > length then reject("section exceeds executable") end
        sections[#sections + 1] = section
    end
    local function file_offset(rva, size)
        for _, section in ipairs(sections) do
            if rva >= section.rva and rva + size <= section.rva + section.size then
                return section.offset + rva - section.rva
            end
        end
        reject("RVA is not file-backed")
    end
    local found, selected, target_rva, entry
    for _, pattern in ipairs(patterns) do
        local tokens, lua_pattern = {}, {}
        for token in pattern:gmatch("%S+") do
            tokens[#tokens + 1] = token
            if token == "??" then
                lua_pattern[#lua_pattern + 1] = "."
            else
                local byte = string.char(assert(tonumber(token, 16)))
                if byte:find("[%(%)%.%%%+%-%*%?%[%]%^%$]") then byte = "%" .. byte end
                lua_pattern[#lua_pattern + 1] = byte
            end
        end
        local matcher, width = table.concat(lua_pattern), #tokens
        for _, section in ipairs(sections) do
            if (section.flags & 0x20000000) ~= 0 then
                local cursor = 0
                while cursor < section.size do
                    local count = math.min(1024 * 1024, section.size - cursor)
                    local extra = math.min(width - 1, section.size - cursor - count)
                    local chunk = read(section.offset + cursor, count + extra)
                    local start = 1
                    while true do
                        local position = chunk:find(matcher, start)
                        if not position or position > count then break end
                        local offset = section.offset + cursor + position - 1
                        if found and found ~= offset then reject("multiple function candidates") end
                        found, selected = offset, pattern
                        target_rva = section.rva + cursor + position - 1
                        entry = chunk:sub(position, position + width - 1)
                        start = position + 1
                    end
                    cursor = cursor + count
                end
            end
        end
    end
    if not found then reject("no recognized function entry in executable") end
    if not validate_entry(entry) then reject("inconsistent function prologue") end
    if exception_size < 12 or exception_size > 16 * 1024 * 1024 or exception_size % 12 ~= 0 then
        reject("invalid exception table")
    end
    local exception_offset = file_offset(exception_rva, exception_size)
    -- PE exception entries are ordered by their BeginAddress RVA.
    local low, high, is_entry = 0, exception_size // 12 - 1, false
    while low <= high do
        local mid = (low + high) // 2
        local start_rva = u32(exception_offset + mid * 12)
        if start_rva == target_rva then
            is_entry = u32(exception_offset + mid * 12 + 4) > target_rva
            break
        elseif start_rva < target_rva then low = mid + 1 else high = mid - 1 end
    end
    if not is_entry then reject("match is not an unwind-table function start") end
    local function reference(displacement, next_instruction)
        return target_rva + next_instruction + string.unpack("<i4", entry, displacement + 1)
    end
    -- The initializer stores &GUObjectArray.ObjObjects; the validated UE 5.6 layout places it at +0x10.
    local global_rva = reference(113, 117) - 0x10
    if reference(7, 11) ~= global_rva + 0x30 or reference(25, 29) ~= global_rva + 0x30
        or reference(40, 44) ~= global_rva + 0x88 or reference(100, 104) ~= global_rva + 0x88
        or reference(119, 127) ~= global_rva + 0xb0 or reference(143, 148) ~= global_rva + 0xb4 then
        reject("initializer references disagree about object-array layout")
    end
    local writable = false
    for _, section in ipairs(sections) do
        if global_rva >= section.rva and global_rva + 0xb8 <= section.rva + section.size
            and (section.flags & 0x80000000) ~= 0 and (section.flags & 0x20000000) == 0 then writable = true end
    end
    if not writable or global_rva % 8 ~= 0 then reject("object-array target is not aligned writable data") end
    return {pattern = selected, rva = target_rva, nt = nt, stamp = stamp, image_size = image_size, result_rva = global_rva}
end

function Register()
    if not expected then
        if not executable then reject("could not derive game path from signature script") end
        local file = io.open(executable, "rb")
        if not file then reject("cannot read adjacent SWZeroCompany.exe") end
        local ok, result = pcall(inspect, file)
        file:close()
        if not ok then error(result, 0) end
        expected = result
        print(string.format("[SWZC %s] unique executable function entry at RVA 0x%X; awaiting runtime match\n", label, expected.rva))
    end
    return expected.pattern
end

function OnMatchFound(address)
    if not expected or math.type(address) ~= "integer" then reject("unexpected scan callback") end
    local base = address - expected.rva
    if base <= 0 or base % 0x10000 ~= 0 then reject("runtime match disagrees with executable RVA") end
    local function u32_at(offset)
        local value = DerefToInt32(base + offset)
        if math.type(value) ~= "integer" then reject("cannot validate loaded image header") end
        return value & 0xffffffff
    end
    if (u32_at(0) & 0xffff) ~= 0x5a4d or u32_at(0x3c) ~= expected.nt
        or u32_at(expected.nt) ~= 0x4550 or u32_at(expected.nt + 8) ~= expected.stamp
        or u32_at(expected.nt + 24 + 56) ~= expected.image_size then
        reject("loaded image does not match inspected executable metadata")
    end
    print(string.format("[SWZC GUObjectArray] resolved validated global at RVA 0x%X\n", expected.result_rva))
    return base + expected.result_rva
end
