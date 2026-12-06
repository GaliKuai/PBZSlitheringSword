local M={}

function M.new(path,log)
    local loaded,players=pcall(function()
        local function bind(name)
            local fn,_,stage=package.loadlib(path,name)
            return assert(fn,'could not bind '..name..' ('..tostring(stage)..')')
        end
        local prepare=bind('PrepareMomentumAudio')
        local exports={}
        for _,cue in ipairs({'1','2','3','4','12','23','123'}) do
            exports[cue]=bind('PlayMomentum'..cue)
        end
        assert(prepare(true),'Windows audio endpoint could not be initialized')
        return exports
    end)
    if not loaded then
        log('MOMENTUM audio unavailable: '..tostring(players))
        return nil
    end

    local playbackFailed=false
    return function(first,last)
        local sequence=tostring(first)
        for cue=first+1,last or first do sequence=sequence..cue end
        local ok,played=pcall(players[sequence],true)
        if (not ok or not played) and not playbackFailed then
            playbackFailed=true
            log('MOMENTUM audio playback failed'..(ok and '' or ': '..tostring(played)))
        end
    end
end

return M
