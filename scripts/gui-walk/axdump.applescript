on run argv
	set target to item 1 of argv -- "sheet" or "window"
	set out to {}
	tell application "System Events"
		tell (first process whose bundle identifier is "ecosanskritiinnovation.Kalsmritikosh")
			if target is "sheet" then
				set els to entire contents of sheet 1 of window 1
			else if target is "sheet2" then
				set els to entire contents of sheet 1 of sheet 1 of window 1
			else
				set els to entire contents of window 1
			end if
			repeat with e in els
				try
					set r to role of e
					set n to ""
					try
						set n to name of e as text
					end try
					set v to ""
					try
						set v to value of e as text
					end try
					set d to ""
					try
						set d to description of e as text
					end try
					if n is not "" or v is not "" or d is not "" then set end of out to r & "|" & n & "|" & d & "|" & v
				end try
			end repeat
		end tell
	end tell
	set AppleScript's text item delimiters to linefeed
	return out as text
end run
