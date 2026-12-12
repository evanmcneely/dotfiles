use AppleScript version "2.4"
use framework "AppKit"
use scripting additions

-- Receives rexlink:// links that macOS hands over when one is clicked, asks
-- Rex which session is in front and which host runs it, and passes them to
-- open-link. Holding ctrl as well (cmd+ctrl+click) opens the link in a split.
on open location theURL
	set flags to (current application's NSEvent's modifierFlags()) as integer
	set mode to ""
	if (flags div 262144) mod 2 = 1 then set mode to "split"

	set sessionID to ""
	set hostName to ""
	try
		with timeout of 2 seconds
			tell application id "com.superlogical.rex"
				set s to current session
				set sessionID to id of s
				if remote of s then set hostName to host name of s
			end tell
		end timeout
	end try
	set opener to (POSIX path of (path to me)) & "Contents/Resources/open-link"
	try
		do shell script quoted form of opener & " " & quoted form of theURL & " " & quoted form of sessionID & " " & quoted form of hostName & " " & quoted form of mode
	on error message
		display notification message with title "RexLink"
	end try
end open location
