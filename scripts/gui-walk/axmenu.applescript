-- Open the menu (pop-up button or menu button) whose accessibility identifier is the first argument, in the app's
-- window or its sheets, and choose the item whose name is the second argument (or starts with it when the
-- third argument is "prefix"). Prints "chosen", "no item: <names>" or "not found".
on run argv
	set ident to item 1 of argv
	set wanted to item 2 of argv
	set byPrefix to false
	if (count of argv) > 2 then set byPrefix to (item 3 of argv is "prefix")
	tell application "System Events"
		tell (first process whose bundle identifier is "ecosanskritiinnovation.Kalsmritikosh")
			set roots to {}
			if (count of sheets of window 1) > 0 then
				if (count of sheets of sheet 1 of window 1) > 0 then set end of roots to sheet 1 of sheet 1 of window 1
				set end of roots to sheet 1 of window 1
			end if
			set end of roots to window 1
			repeat with r in roots
				set els to entire contents of r
				repeat with e in els
					try
						set hit to false
						if ident starts with "name:" then
							if (role of e is "AXMenuButton" or role of e is "AXPopUpButton") and (name of e as text) is (text 6 thru -1 of ident) then set hit to true
						else if (value of attribute "AXIdentifier" of e) is ident then
							set hit to true
						end if
						if hit then
							click e
							delay 0.8
							set m to menu 1 of e
							set names to {}
							repeat with mi in menu items of m
								set n to ""
								try
									set n to name of mi as text
								end try
								set end of names to n
								if n is wanted or (byPrefix and n starts with wanted) then
									click mi
									return "chosen"
								end if
							end repeat
							key code 53
							set AppleScript's text item delimiters to " / "
							return "no item: " & (names as text)
						end if
					end try
				end repeat
			end repeat
		end tell
	end tell
	return "not found"
end run
