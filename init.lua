local Dora = require("Dora")

local unsupported = Dora.GodotNode.getUnsupportedReason()
assert(unsupported == "", unsupported)

local projectFile = Dora.Content:getFullPath("project.godot")
assert(Dora.Content:exist(projectFile), "找不到《符拍》的 project.godot")

local width, height = 1280, 720
local game = assert(
    Dora.GodotNode(Dora.Path:getPath(projectFile), "", width, height, 3),
    "无法创建《符拍》的 GodotNode，请查看 Dora 日志"
)

local function fitViewport()
    local size = Dora.View.size
    local scale = math.min(size.width / width, size.height / height)
    game.scaleX, game.scaleY = scale, scale
end

fitViewport()
game:addTo(Dora.Director.ui)

local ready = false
game:schedule(function()
    if game.lastError ~= "" then
        print("《符拍》启动失败：" .. game.lastError)
        game:removeFromParent()
        return true
    end
    fitViewport()
    if game.running and not ready then
        ready = true
        print("《符拍》Godot 工程已就绪")
    end
    return false
end)
