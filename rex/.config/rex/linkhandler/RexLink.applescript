-- Receives rexlink:// links that macOS hands over when one is clicked, asks
-- Rex which session is in front, and passes both to open-link.
on open location theURL
	set sessionID to ""
	try
		with timeout of 2 seconds
			tell application id "com.superlogical.rex" to set sessionID to id of current session
		end timeout
	end try
	set opener to (POSIX path of (path to me)) & "Contents/Resources/open-link"
	try
		do shell script quoted form of opener & " " & quoted form of theURL & " " & quoted form of sessionID
	on error message
		display notification message with title "RexLink"
	end try
end open location
