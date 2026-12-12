-- Click the element of the app's window (or its sheet, or a sheet on that sheet) whose accessibility identifier is the
-- given one. A second argument "focus" focuses it instead (a text field, before typing).
on run argv
	set ident to item 1 of argv
	set mode to "click"
	if (count of argv) > 1 then set mode to item 2 of argv
	tell application "System Events"
		tell (first process whose bundle identifier is "ecosanskritiinnovation.Kalsmritikosh")
			set roots to {}
			if (count of sheets of window 1) > 0 then
				try
					if (count of sheets of sheet 1 of window 1) > 0 then set end of roots to sheet 1 of sheet 1 of window 1
				end try
				set end of roots to sheet 1 of window 1
			end if
			set end of roots to window 1
			repeat with r in roots
				set els to entire contents of r
				repeat with e in els
					try
						if (value of attribute "AXIdentifier" of e) is ident then
							if mode is "focus" then
								set value of attribute "AXFocused" of e to true
								return "focused"
							end if
							if mode starts with "radio:" then
								-- a segmented picker: click its segment whose name or description contains the text
								set want to text 7 thru -1 of mode
								repeat with rb in (radio buttons of e)
									set d to ""
									try
										set d to (description of rb as text) & " " & (name of rb as text)
									end try
									if d contains want then
										click rb
										return "clicked"
									end if
								end repeat
								return "no segment"
							end if
							click e
							return "clicked"
						end if
					end try
				end repeat
			end repeat
		end tell
	end tell
	return "not found"
end run
