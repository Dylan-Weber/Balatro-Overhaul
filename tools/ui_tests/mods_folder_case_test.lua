-- Mods written for desktop Balatro load their own files with paths like
-- "Mods/<folder>/assets/1x/x.png": Steamodded's mod.path ends in ".../Mods/<folder>/",
-- and some mods cut that down with path:match("Mods/[^/]+") (Cardsauce's speen.lua).
-- Overhaul keeps mods in a lowercase "mods" folder, and the Android filesystem is case
-- sensitive, so every LÖVE function that opens a file by path must find "Mods/...",
-- "MODS/..." or any other casing in the real "mods" folder. Before this only some
-- love.filesystem functions handled the exact spelling "Mods/"; love.graphics.newImage
-- and the other loaders crashed Cardsauce at start ("Could not open file
-- Mods/Cardsauce-main/assets/1x/jokers/speenBase.png").
-- Usage: luajit tools/ui_tests/mods_folder_case_test.lua <path to modloader/boot.lua>
local boot_path = arg[1] or "game/files/modloader/boot.lua"
local failure_count, check_count = 0, 0
local function expect(condition, message)
    check_count = check_count + 1
    if not condition then failure_count = failure_count + 1; print("FAIL " .. message) end
end

-- A case-sensitive file tree like Android's: only "mods/Cardsauce-main/..." exists.
local existing_files = {
    ["mods/Cardsauce-main/assets/1x/jokers/speenBase.png"] = true,
    ["mods/Cardsauce-main/assets/sounds/speen.ogg"] = true,
    ["mods/Cardsauce-main/config.lua"] = true,
}
local opened_paths = {}
local function file_opener(function_label)
    return function(path, ...)
        opened_paths[#opened_paths + 1] = function_label .. ':' .. tostring(path)
        if type(path) == 'string' and not existing_files[path] then
            error("Could not open file " .. path .. ". Does not exist.", 0)
        end
        return {opened = path, extra_arguments = select('#', ...)}
    end
end

love = {
    filesystem = {read = file_opener('read'), getInfo = function(path) return existing_files[path] and {type = 'file'} or nil end,
        newFileData = file_opener('newFileData')},
    graphics = {newImage = file_opener('newImage'), newFont = file_opener('newFont'), newShader = file_opener('newShader')},
    audio = {newSource = file_opener('newSource')},
    image = {newImageData = file_opener('newImageData')},
    sound = {newSoundData = file_opener('newSoundData')},
}

local Boot = dofile(boot_path)
expect(type(Boot.mods_case) == 'function', "boot.lua has Boot.mods_case")
Boot.mods_case(Boot.root)

-- Cardsauce's own path building, from its Steamodded mod.path.
local cardsauce_mod_path = "/data/data/com.example/files/save/Overhaul/Mods/Cardsauce-main/"
local cardsauce_relative_path = cardsauce_mod_path:match("Mods/[^/]+") .. '/'
local image_ok, image_or_error = pcall(love.graphics.newImage, cardsauce_relative_path .. 'assets/1x/jokers/speenBase.png')
expect(image_ok, "love.graphics.newImage finds Mods/... in the mods folder (" .. tostring(image_ok and '' or image_or_error) .. ")")
expect(image_ok and image_or_error.opened == "mods/Cardsauce-main/assets/1x/jokers/speenBase.png", "newImage opened the real path")

for _, path_spelling in ipairs({"Mods/Cardsauce-main/config.lua", "MODS/Cardsauce-main/config.lua", "mOdS/Cardsauce-main/config.lua", "mods/Cardsauce-main/config.lua"}) do
    local read_ok = pcall(love.filesystem.read, path_spelling)
    expect(read_ok, "love.filesystem.read finds " .. path_spelling)
end
local sound_ok = pcall(love.audio.newSource, "Mods/Cardsauce-main/assets/sounds/speen.ogg", "static")
expect(sound_ok, "love.audio.newSource finds Mods/... and keeps its other arguments")
expect(pcall(love.sound.newSoundData, "Mods/Cardsauce-main/assets/sounds/speen.ogg"), "love.sound.newSoundData finds Mods/...")
expect(pcall(love.image.newImageData, "Mods/Cardsauce-main/assets/1x/jokers/speenBase.png"), "love.image.newImageData finds Mods/...")
expect(pcall(love.filesystem.newFileData, "Mods/Cardsauce-main/config.lua"), "love.filesystem.newFileData finds Mods/...")
expect(love.filesystem.getInfo("Mods/Cardsauce-main/config.lua") ~= nil, "love.filesystem.getInfo finds Mods/...")

-- Paths that are not the mods folder are left alone.
expect(Boot.mods_case_path("Modsfolder/x.png", "mods") == "Modsfolder/x.png", "a folder that only starts with Mods is not changed")
expect(Boot.mods_case_path("resources/textures/1x/Jokers.png", "mods") == "resources/textures/1x/Jokers.png", "game paths are not changed")
expect(Boot.mods_case_path("Mods", "mods") == "mods", "the bare folder name is matched too")
local shader_code = "vec4 effect(vec4 colour, Image texture, vec2 texture_coords, vec2 screen_coords) { return colour; }"
expect(Boot.mods_case_path(shader_code, "mods") == shader_code, "shader code passed to newShader is not changed")
local non_string_argument = {width = 1}
expect(Boot.mods_case_path(non_string_argument, "mods") == non_string_argument, "non-string arguments are passed through")

-- A missing file still fails like before.
expect(not pcall(love.graphics.newImage, "Mods/Cardsauce-main/missing.png"), "a missing file still fails")

print(string.format("%d/%d checks passed", check_count - failure_count, check_count))
os.exit(failure_count == 0 and 0 or 1)
