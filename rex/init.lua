-- Toggle lanegraph in a centered floating layer over the focused pane's tab.
-- Works only inside Rex, and skips registering the shortcut when lanegraph
-- is not installed on the machine.

local KEY = "alt+cmd+g"
local FLOAT_LABEL = "lanegraph"
-- [x, y, width, height] as fractions of the window.
local FLOAT_BOUNDS = { 0.1, 0.1, 0.8, 0.8 }
local TERMINAL = "com.superlogical.terminal"

local function find_lanegraph()
  if type(rex) ~= "table" or rex.exec == nil then
    return nil
  end

  local candidates = {}
  local override = os.getenv("LANEGRAPH_BIN")
  if override and override ~= "" then
    candidates[#candidates + 1] = override
  end
  candidates[#candidates + 1] = "lanegraph"

  local home = os.getenv("HOME") or os.getenv("USERPROFILE") or ""
  if home ~= "" then
    candidates[#candidates + 1] = home .. "/.local/bin/lanegraph"
    candidates[#candidates + 1] = home .. "/go/bin/lanegraph"
    candidates[#candidates + 1] = home .. "/Personal/lanegraph/lanegraph"
  end
  candidates[#candidates + 1] = "/opt/homebrew/bin/lanegraph"
  candidates[#candidates + 1] = "/usr/local/bin/lanegraph"

  local script = [[
for p in "$@"; do
  if [ -x "$p" ]; then printf '%s\n' "$p"; exit 0; fi
  q=$(command -v "$p" 2>/dev/null) || continue
  if [ -n "$q" ] && [ -x "$q" ]; then printf '%s\n' "$q"; exit 0; fi
done
exit 1
]]

  local argv = { "sh", "-c", script, "sh" }
  for _, candidate in ipairs(candidates) do
    argv[#argv + 1] = candidate
  end

  local ok, res = pcall(function()
    return rex.exec(argv)
  end)
  if ok and res and res.ok then
    local path = (res.stdout or ""):gsub("%s+$", "")
    if path ~= "" then
      return path
    end
  end
  return nil
end

local function url_decode(s)
  return (s:gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end))
end

local function block_cwd(block_id)
  local ok, proc = pcall(rex.block.call, TERMINAL, "process", { block_id = block_id })
  if ok and proc and proc.foreground and proc.foreground.cwd then
    return proc.foreground.cwd
  end
  local ok2, info = pcall(rex.block.call, TERMINAL, "pwd", { block_id = block_id })
  if ok2 and info and info.pwd then
    local path = url_decode((info.pwd:gsub("^file://[^/]*", "")))
    if path:sub(1, 1) == "/" then
      return path
    end
  end
end

local function focused_block_id()
  local view = rex.session.view{}
  for _, win in ipairs(view and view.windows or {}) do
    if win.window_id == view.active_window_id then
      return win.focused_block_id
    end
  end
end

local function inspect_block(block_id)
  if not block_id then return nil end
  local desc = rex.session.describe_block{ block_id = block_id }
  if desc and desc.block then
    return desc.block.window_id, block_cwd(block_id)
  end
end

local function find_float_layer(window_id)
  if not window_id then return nil, nil end
  local view = rex.session.view{}
  for _, win in ipairs(view and view.windows or {}) do
    if win.window_id == window_id then
      for _, layer in ipairs(win.layers or {}) do
        if layer.kind == "floating" then
          for _, blk in ipairs(layer.blocks or {}) do
            if blk.label == FLOAT_LABEL then
              return layer, win
            end
          end
        end
      end
    end
  end
end

local function layer_has_focus(layer, win)
  for _, blk in ipairs(layer.blocks or {}) do
    if blk.block_id == win.focused_block_id then
      return true
    end
  end
  return false
end

local rex_ready = type(rex) == "table"
  and type(rex.action) == "function"
  and type(rex.bind) == "function"
  and type(rex.session) == "table"
local lanegraph = rex_ready and find_lanegraph() or nil

if rex_ready and lanegraph ~= nil then
  rex.action{
    name = "open_lanegraph",
    title = "Toggle Lanegraph in Floating Pane",
    description = "Open lanegraph in a centered floating layer, focus it, or close it if focused.",
    keywords = "lanegraph git diff zg float floating overlay",
    run = function(ctx)
      local window_id, cwd = inspect_block(ctx.block_id)
      if not window_id then
        window_id, cwd = inspect_block(focused_block_id())
      end

      local layer, win = find_float_layer(window_id)
      if layer then
        if layer_has_focus(layer, win) then
          local _, err = rex.session.close_layer{ layer_id = layer.layer_id }
          if err ~= nil then error(err, 0) end
          return { closed = layer.layer_id }
        end
        local _, err = rex.session.set_layer_state{
          layer_id = layer.layer_id,
          state = "normal",
          focus = true,
        }
        if err ~= nil then error(err, 0) end
        return { focused = layer.layer_id }
      end

      local res, err = rex.session.new_layer{
        window_id = window_id,
        bounds = FLOAT_BOUNDS,
        focus = true,
        layout = rex.layout.block{
          flavor = "com.superlogical.terminal.shell",
          label = FLOAT_LABEL,
          options = {
            command = { lanegraph },
            cwd = cwd or os.getenv("HOME"),
          },
        },
      }
      if err ~= nil then error(err, 0) end
      return { layer_id = res.layer_id, block_ids = res.block_ids }
    end,
  }

  rex.bind(KEY, "open_lanegraph")
end
