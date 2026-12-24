s=$(date +%s)
/usr/bin/osascript -e 'on run argv' -e 'set r to display dialog (item 2 of argv) with title (item 1 of argv) buttons {"Allow", "Don'"'"'t Allow"} default button "Don'"'"'t Allow" with icon caution giving up after 4' -e 'return (button returned of r) & "|" & (gave up of r)' -e 'end run' "Pocket" "probe" </dev/null
echo "osascript exit=$? took=$(( $(date +%s) - s ))s"
