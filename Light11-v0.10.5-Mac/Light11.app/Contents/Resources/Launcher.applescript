on run argv
    set res to item 1 of argv
    repeat
        try
            display dialog "LIGHT11  •  Windows 11 USB Maker" & return & return & "Select an original Windows ISO and a blank external USB drive." with title "Light11" buttons {"Quit", "Create USB"} default button "Create USB" cancel button "Quit"
            try
                do shell script "export PATH=/opt/homebrew/bin:/usr/local/bin:$PATH; command -v wimlib-imagex"
            on error
                display dialog "The USB builder needs wimlib. Install Homebrew if necessary, then run brew install wimlib in Terminal." with title "Missing dependency" buttons {"OK"} default button "OK"
                return
            end try
            set isoFile to choose file with prompt "Choose an original Windows 11 x64 ISO"
            set isoPath to POSIX path of isoFile
            if isoPath does not end with ".iso" then error "Select a Windows .iso file."
            set usbFolder to choose folder with prompt "Select the root of a blank external FAT32 USB drive (not a folder inside it)" default location (POSIX file "/Volumes" as alias)
            set usbPath to POSIX path of usbFolder
            if usbPath ends with "/" then set usbPath to text 1 thru -2 of usbPath
            do shell script "/bin/bash " & quoted form of (res & "/Check-USB.sh") & " " & quoted form of usbPath
            display dialog "ISO: " & isoPath & return & return & "USB: " & usbPath & return & return & "The selected USB must be blank. Light11 does not format it. Terminal will ask you to type YES before copying files. Keep this app available until the process finishes." with title "Confirm USB target" buttons {"Cancel", "Open Terminal"} default button "Open Terminal" cancel button "Cancel" with icon caution
            set cmd to "/bin/bash " & quoted form of (res & "/Kit/makeusb.command") & " " & quoted form of isoPath & " " & quoted form of usbPath
            tell application "Terminal"
                activate
                do script cmd
            end tell
            return
        on error errText number errNum
            if errNum is -128 then return
            display dialog errText with title "Light11" buttons {"OK"} default button "OK" with icon caution
        end try
    end repeat
end run
