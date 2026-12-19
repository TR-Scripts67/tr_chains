-- Minimal JSON for the test harness: sorted keys, empty tables as [].
local json = {}

local function encString(v)
  v = v:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\n', '\\n')
  return '"' .. v .. '"'
end

local function enc(v)
  local t = type(v)
  if t == 'string' then return encString(v) end
  if t == 'number' or t == 'boolean' then return tostring(v) end
  if t == 'nil' then return 'null' end
  local keys = {}
  for k in pairs(v) do keys[#keys + 1] = k end
  if #keys == 0 then return '[]' end
  if #v == #keys then
    local out = {}
    for i = 1, #v do out[i] = enc(v[i]) end
    return '[' .. table.concat(out, ',') .. ']'
  end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  local out = {}
  for _, k in ipairs(keys) do out[#out + 1] = encString(tostring(k)) .. ':' .. enc(v[k]) end
  return '{' .. table.concat(out, ',') .. '}'
end

function json.encode(v) return enc(v) end

function json.decode(str)
  local i = 1
  local function ws() i = str:find('[^%s]', i) or #str + 1 end

  local function parseString()
    local j, out = i + 1, {}
    while true do
      local c = str:sub(j, j)
      if c == '' then error('bad string') end
      if c == '"' then i = j + 1; return table.concat(out) end
      if c == '\\' then
        j = j + 1
        c = str:sub(j, j)
        out[#out + 1] = c == 'n' and '\n' or c
      else
        out[#out + 1] = c
      end
      j = j + 1
    end
  end

  local val
  val = function()
    ws()
    local c = str:sub(i, i)
    if c == '{' then
      i = i + 1
      local out = {}
      ws()
      if str:sub(i, i) == '}' then i = i + 1; return out end
      while true do
        ws()
        local k = parseString()
        ws()
        assert(str:sub(i, i) == ':', 'bad json')
        i = i + 1
        out[k] = val()
        ws()
        local d = str:sub(i, i)
        i = i + 1
        if d == '}' then return out end
        assert(d == ',', 'bad json')
      end
    elseif c == '[' then
      i = i + 1
      local out = {}
      ws()
      if str:sub(i, i) == ']' then i = i + 1; return out end
      while true do
        out[#out + 1] = val()
        ws()
        local d = str:sub(i, i)
        i = i + 1
        if d == ']' then return out end
        assert(d == ',', 'bad json')
      end
    elseif c == '"' then
      return parseString()
    elseif str:sub(i, i + 3) == 'true' then
      i = i + 4; return true
    elseif str:sub(i, i + 4) == 'false' then
      i = i + 5; return false
    elseif str:sub(i, i + 3) == 'null' then
      i = i + 4; return nil
    end
    local num = str:match('^-?[%d.eE+-]+', i)
    if not num then error('bad json') end
    i = i + #num
    return math.tointeger(tonumber(num)) or tonumber(num)
  end

  local out = val()
  ws()
  if i <= #str then error('trailing') end
  return out
end

return json
