#!/bin/bash
cd "$(dirname "$0")" || exit

case "${LANG:0:2}" in
	ru)
		NO_PWSH_MSG="Ошибка: PowerShell (pwsh) не установлен."
		PROMPT_MSG="Нажмите любую клавишу для выхода..."
		;;
	*)
		NO_PWSH_MSG="Error: PowerShell (pwsh) is not installed."
		PROMPT_MSG="Press any key to exit..."
		;;
esac

EXIT_CODE=0
if command -v pwsh &>/dev/null; then
	pwsh -NoProfile -File "./IPA_Downloader.ps1"
else
	echo ""
	echo "$NO_PWSH_MSG"
	EXIT_CODE=1
fi

echo ""
echo -n "$PROMPT_MSG"
read -n 1 -s -r
echo ""
exit $EXIT_CODE
