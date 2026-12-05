local M={}

function M.new(scriptDir,output)
    local helper=(scriptDir..'../Tools/RecorderFeedback.exe'):gsub('/','\\')
    local feedback={}

    function feedback.stage(id)
        local ok=os.execute([[mkdir "%LOCALAPPDATA%\PBZHookRecorder\pending\]]..id..[[" 2>NUL]])
        if ok then return output..'pending/'..id end
    end

    function feedback.launch(action,id)
        local file=io.open(helper,'rb')
        if not file then return nil,'Tools/RecorderFeedback.exe missing' end
        file:close()
        if helper:find('[%%"\r\n]') then return nil,'unsupported helper path' end
        return os.execute('start "" /b "'..helper..'" '..action..(id and ' '..id or ''))
    end

    function feedback.publishByTime(staged,id)
        return os.rename(staged,output..id)
    end

    return feedback
end

return M
