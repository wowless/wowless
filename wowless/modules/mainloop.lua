return function(eventqueue, region, scripterrorqueue, scripts, time, visibility, warningqueue, xmleval, xmlwarningqueue)
  local Advance = time.Advance
  local DrainEvents = eventqueue.DrainEvents
  local DrainScriptErrors = scripterrorqueue.DrainScriptErrors
  local DrainWarnings = warningqueue.DrainWarnings
  local DumpXmlWarnings = xmlwarningqueue.Dump
  local frames = xmleval.frames
  local GetRect = region.GetRect
  local IsVisible = visibility.IsVisible
  local RunScript = scripts.RunScript

  local function NextFrame(elapsed)
    DrainEvents()
    DumpXmlWarnings()
    DrainWarnings()
    DrainScriptErrors()
    Advance(elapsed)
    for frame in frames:entries() do
      if IsVisible(frame) then
        RunScript(frame, 'OnUpdate', elapsed)
      end
    end
    for frame in frames:entries() do
      if IsVisible(frame) then
        GetRect(frame) -- force recomputation if dirty
      end
    end
  end

  return {
    NextFrame = NextFrame,
  }
end
