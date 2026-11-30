-- «Распаковщик RAR»: откройте .rar двойным щелчком, перетащите архивы на значок
-- или запустите приложение и выберите файлы. Результат появляется рядом с архивом.

on run
	try
		set theFiles to choose file with prompt "Выберите архив(ы) для распаковки:" default location (path to downloads folder) with multiple selections allowed
	on error number -128
		return
	end try
	unpack(theFiles)
end run

on open theFiles
	unpack(theFiles)
end open

on unpack(theFiles)
	set helper to "/bin/bash " & quoted form of (POSIX path of (path to resource "extract.sh"))
	set args to ""
	repeat with f in theFiles
		set args to args & " " & quoted form of (POSIX path of f)
	end repeat

	-- Находим первые тома и убираем повторы (если перетащили все части).
	set archives to {}
	set problems to {}
	set AppleScript's text item delimiters to tab
	repeat with ln in paragraphs of (do shell script helper & " --plan" & args)
		set fields to text items of ln
		if (count of fields) ≥ 2 then
			if item 1 of fields is "A" then
				set end of archives to item 2 of fields
			else
				set reason to ""
				if (count of fields) ≥ 3 then set reason to item 3 of fields
				set end of problems to (item 2 of fields) & " — " & reason
			end if
		end if
	end repeat
	set AppleScript's text item delimiters to ""

	set results to {}
	set total to count of archives
	if total > 0 then
		set progress total steps to total
		set progress completed steps to 0
	end if
	repeat with i from 1 to total
		set a to item i of archives
		set aName to fileName(a)
		set progress description to "Распаковка " & i & " из " & total
		set progress additional description to aName
		try
			set out to paragraphs of (do shell script helper & " " & quoted form of a)
			set end of results to item 1 of out
			if (count of out) > 1 then set end of problems to aName & " — " & (item 2 of out)
		on error errMsg number errNum
			if errNum is -128 then exit repeat
			set end of problems to aName & " — " & errMsg
		end try
		set progress completed steps to i
	end repeat

	if results is not {} then
		do shell script "open -R " & quoted form of (item 1 of results)
	end if
	if problems is not {} then
		set AppleScript's text item delimiters to return & return
		set msg to problems as text
		set AppleScript's text item delimiters to ""
		display alert "Не всё удалось распаковать" message msg as warning
	end if
end unpack

on fileName(p)
	set AppleScript's text item delimiters to "/"
	set n to last text item of p
	set AppleScript's text item delimiters to ""
	return n
end fileName
