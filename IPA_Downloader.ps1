# Переключение рабочей директории в папку со скриптом:
Set-Location -LiteralPath $PSScriptRoot

# Версия скрипта:
$ScriptVersion = "4.6.6b"

# Переменная состояния keychain-passphrase:
$script:KeychainEnabled = $false

# Переменная состояния запроса покупки или загрузки на всех аккаунтах:
$script:BatchAllAccountsEnabled = $true

# Переменная состояния проверки обновлений при запуске:
$script:UpdateCheckEnabled = $true

# Переменная состояния добавления ID приложения в финальное имя файла:
$script:FinalAppNameID = $false

# Переменная состояния добавления минимальной версии iOS в финальное имя файла:
$script:FinalAppNameMinIOS = $true

# Переменная состояния добавления аккаунта в финальное имя файла:
$script:FinalAppNameAccount = $true

# Максимальное число одновременно запускаемых процессов ipatool при запросе метаданных версий:
$script:IpatoolMaxParallel = 4

# Виды покупок, исключаемые из списка приложений из истории покупок аккаунта Apple:
$script:AccountExcludedKinds = @("TopUp", "Subscription", "In-App Purchase", "Ringtone", "Book", "Playlist", "Song", "Video", "Movie", "Movie (HD)")

# Определение операционной системы:
$IsWin = $false
$IsMac = $false
$IsLin = $false

if ($PSVersionTable.PSEdition -eq 'Core') {
	# Определение платформы через встроенные переменные PowerShell Core:
	$IsWin = $IsWindows
	$IsMac = $IsMacOS
	$IsLin = $IsLinux
} else {
	# Определение Windows в Windows PowerShell 5.1:
	$IsWin = $true
}

# Определение папок MainApp, Files и файла настроек:
$MainAppFolderPath = Join-Path -Path $PSScriptRoot -ChildPath "MainApp"
$FilesFolderPath = Join-Path -Path $PSScriptRoot -ChildPath "Files"
$SettingsFilePath = Join-Path -Path $FilesFolderPath -ChildPath "Settings.txt"

# Список настроек, которые сохраняются и используются в скрипте:
$script:SettingsKeys = @('Language', 'Mode', 'DebugEnabled', 'KeychainEnabled', 'BatchAllAccountsEnabled', 'UpdateCheckEnabled', 'IpatoolMaxParallel', 'FinalAppNameID', 'FinalAppNameMinIOS', 'FinalAppNameAccount')

# Функция чтения настроек из Files/Settings.txt:
function Get-Settings {
	$Settings = [ordered]@{}
	
	if (Test-Path -LiteralPath $SettingsFilePath) {
		Get-Content -LiteralPath $SettingsFilePath -ErrorAction SilentlyContinue | ForEach-Object {
			if ($_ -match '^\s*([^=]+?)\s*=\s*(.*)$') {
				# Пропуск некорректных настроек:
				if ($script:SettingsKeys -contains $Matches[1]) {
					$Settings[$Matches[1]] = $Matches[2].Trim()
				}
			}
		}
	}
	
	return $Settings
}

# Функция сохранения настроек в Files/Settings.txt:
function Set-Setting {
	param (
		[string]$Key,
		[string]$Value
	)
	
	# Сохранение используемых настроек:
	if ($script:SettingsKeys -notcontains $Key) { return }
	
	$Settings = Get-Settings
	
	# Пропуск записи при неизменном значении:
	if ($Settings[$Key] -ceq $Value) { return }
	
	$Settings[$Key] = $Value
	
	$Lines = foreach ($K in $Settings.Keys) { "$K=$($Settings[$K])" }
	
	Set-Content -LiteralPath $SettingsFilePath -Value $Lines -Force
}

# Функция сохранения нескольких настроек в Files/Settings.txt за одну запись:
function Set-Settings {
	param ([System.Collections.IDictionary]$Values)
	
	$Settings = Get-Settings
	$IsChanged = $false
	
	foreach ($Key in $Values.Keys) {
		# Сохранение используемых настроек:
		if ($script:SettingsKeys -notcontains $Key) { continue }
		
		# Пропуск записи при неизменном значении:
		$Value = [string]$Values[$Key]
		if ($Settings[$Key] -ceq $Value) { continue }
		
		$Settings[$Key] = $Value
		$IsChanged = $true
	}
	
	if (-not $IsChanged) { return }
	
	$Lines = foreach ($K in $Settings.Keys) { "$K=$($Settings[$K])" }
	
	Set-Content -LiteralPath $SettingsFilePath -Value $Lines -Force
}

# Функция удаления некорректных данных из Files/Settings.txt:
function Remove-UnusedSettings {
	if (!(Test-Path -LiteralPath $SettingsFilePath)) { return }
	
	$CurrentLines = @(Get-Content -LiteralPath $SettingsFilePath -ErrorAction SilentlyContinue)
	if ($CurrentLines.Count -eq 0) { return }
	
	$Settings = Get-Settings
	
	# Удаление файла при отсутствии используемых настроек:
	if ($Settings.Count -eq 0) {
		Remove-Item -LiteralPath $SettingsFilePath -Force -ErrorAction SilentlyContinue
		return
	}
	
	$Lines = @(foreach ($K in $Settings.Keys) { "$K=$($Settings[$K])" })
	
	# Перезапись файла при наличии некорректных данных:
	if (($Lines -join "`n") -ne ($CurrentLines -join "`n")) {
		Set-Content -LiteralPath $SettingsFilePath -Value $Lines -Force
	}
}

# Удаление некорректных данных из Files/Settings.txt при запуске:
Remove-UnusedSettings

# Загрузка сохраненных настроек или значений по умолчанию:
$SavedSettings = Get-Settings
$script:CurrentLang = if ($SavedSettings['Language'] -match '^(RU|EN)$') { $SavedSettings['Language'] } else { "RU" }
$script:WorkMode = if ($SavedSettings['Mode'] -in @('Downloader', 'Installer')) { $SavedSettings['Mode'] } else { $null }
$script:IsDebugEnabled = $SavedSettings['DebugEnabled'] -eq 'True'
$script:KeychainEnabled = if ($SavedSettings['KeychainEnabled'] -in @('True', 'False')) { $SavedSettings['KeychainEnabled'] -eq 'True' } else { $script:KeychainEnabled }
$script:BatchAllAccountsEnabled = if ($SavedSettings['BatchAllAccountsEnabled'] -in @('True', 'False')) { $SavedSettings['BatchAllAccountsEnabled'] -eq 'True' } else { $script:BatchAllAccountsEnabled }
$script:UpdateCheckEnabled = if ($SavedSettings['UpdateCheckEnabled'] -in @('True', 'False')) { $SavedSettings['UpdateCheckEnabled'] -eq 'True' } else { $script:UpdateCheckEnabled }
$script:FinalAppNameID = if ($SavedSettings['FinalAppNameID'] -in @('True', 'False')) { $SavedSettings['FinalAppNameID'] -eq 'True' } else { $script:FinalAppNameID }
$script:FinalAppNameMinIOS = if ($SavedSettings['FinalAppNameMinIOS'] -in @('True', 'False')) { $SavedSettings['FinalAppNameMinIOS'] -eq 'True' } else { $script:FinalAppNameMinIOS }
$script:FinalAppNameAccount = if ($SavedSettings['FinalAppNameAccount'] -in @('True', 'False')) { $SavedSettings['FinalAppNameAccount'] -eq 'True' } else { $script:FinalAppNameAccount }
$script:IpatoolMaxParallel = if ($SavedSettings['IpatoolMaxParallel'] -match '^[1-9][0-9]*$') { if ($SavedSettings['IpatoolMaxParallel'].Length -gt 3) { 100 } else { [Math]::Min([int]$SavedSettings['IpatoolMaxParallel'], 100) } } else { $script:IpatoolMaxParallel }

# Замена некорректного значения IpatoolMaxParallel в Files/Settings.txt при запуске:
if ($SavedSettings.Contains('IpatoolMaxParallel')) {
	Set-Setting -Key "IpatoolMaxParallel" -Value $script:IpatoolMaxParallel
}

# Включение TLS 1.2 для совместимости со старыми версиями операционных систем:
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

# Функция запуска параллельных запросов к репозиторию:
function Start-StartupRequests {
	$script:StartupRequests = [PSCustomObject]@{
		Client = $null
		AppsList = $null
		Warning = $null
		Release = $null
	}
	
	try {
		Add-Type -AssemblyName System.Net.Http
		
		$Client = New-Object System.Net.Http.HttpClient
		$Client.Timeout = [TimeSpan]::FromSeconds(5)
		
		# User-Agent:
		$Client.DefaultRequestHeaders.UserAgent.ParseAdd("IPA_Downloader/$ScriptVersion")
		
		# Параллельные запросы:
		$script:StartupRequests.Client = $Client
		$script:StartupRequests.AppsList = $Client.GetByteArrayAsync("https://raw.githubusercontent.com/kda2495/IPA_Downloader/refs/heads/main/Files/AppsList.txt")
		$script:StartupRequests.Warning = $Client.GetByteArrayAsync("https://raw.githubusercontent.com/kda2495/IPA_Downloader/refs/heads/main/Files/Warning.txt")
		# Запрос информации о последнем релизе при включенной проверке обновлений:
		if ($script:UpdateCheckEnabled) {
			$script:StartupRequests.Release = $Client.GetByteArrayAsync("https://api.github.com/repos/kda2495/IPA_Downloader/releases/latest")
		}
	} catch { }
}

# Запуск параллельных запросов к репозиторию сразу после чтения настроек:
Start-StartupRequests

# Определение архитектуры macOS и Linux:
if (-not $IsWin) {
	$script:Arch = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString().ToLower()
}

# Функция вычисления папки с ipatool под текущую операционную систему и архитектуру:
function Get-ArchSubFolder {
	if ($IsWin) { return "windows_amd64" }
	elseif ($IsMac) {
		if ($script:Arch -eq "arm64") { return "macOS_arm64" }
		else { return "macOS_amd64" }
	} elseif ($IsLin) {
		if ($script:Arch -eq "arm64") { return "linux_arm64" }
		else { return "linux_amd64" }
	}
}

# Определение папки с ipatool под текущую систему и архитектуру:
$script:ArchSubFolder = Get-ArchSubFolder

# Определение основных папок и переменных:
$OSVersion = [System.Environment]::OSVersion
$PSVersion = $PSVersionTable.PSVersion.ToString()
$script:BinaryFolderPath = Join-Path -Path $MainAppFolderPath -ChildPath $script:ArchSubFolder
$PurchasedAppsListFilePath = Join-Path -Path $FilesFolderPath -ChildPath "PurchasedAppsList.json"
$AppsFolderPath = Join-Path -Path $PSScriptRoot -ChildPath "Apps"
$ipatoolHomePath = Join-Path -Path $HOME -ChildPath ".ipatool"
$LoginFilePath = Join-Path -Path $ipatoolHomePath -ChildPath "login"
$AuthFileNames = @("account", "cookies", "login")
$AccountNameFileName = "name"
$AccountStorefrontFileName = "storefront"
$AdiStateFileName = "adi-state"
$TempFolderPath = $AppsFolderPath
$TempipaFilePath = Join-Path -Path $TempFolderPath -ChildPath "Temp.ipa"
$AppsListPath = Join-Path -Path $FilesFolderPath -ChildPath "AppsList.txt"
$AppsListCustomPath = Join-Path -Path $FilesFolderPath -ChildPath "AppsListCustom.txt"
$AppsListTempPath = Join-Path -Path $FilesFolderPath -ChildPath "AppsList_tmp.txt"
$WarningPath = Join-Path -Path $FilesFolderPath -ChildPath "Warning.txt"
$WarningTempPath = Join-Path -Path $FilesFolderPath -ChildPath "Warning_tmp.txt"

# Настройка консоли на Windows:
if ($IsWin) {
	# Установка шрифта консоли вне Windows Terminal:
	if (-not $env:WT_SESSION) {
		# Компиляция типа при первом запуске в текущей сессии:
		if (-not ('ConsoleFont' -as [type])) {
			Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class ConsoleFont {
	[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
	public struct CONSOLE_FONT_INFO_EX {
		public uint cbSize;
		public uint nFont;
		public short dwFontSizeX;
		public short dwFontSizeY;
		public int FontFamily;
		public int FontWeight;
		[MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
		public string FaceName;
	}
	[DllImport("kernel32.dll", SetLastError = true)]
	public static extern bool SetCurrentConsoleFontEx(IntPtr hConsoleOutput, bool bMaximumWindow, ref CONSOLE_FONT_INFO_EX lpConsoleCurrentFontEx);
	[DllImport("kernel32.dll", SetLastError = true)]
	public static extern IntPtr GetStdHandle(int nStdHandle);
	public static void SetFont(string fontName, short fontSize = 12) {
		IntPtr hConsole = GetStdHandle(-11);
		CONSOLE_FONT_INFO_EX fontInfo = new CONSOLE_FONT_INFO_EX();
		fontInfo.cbSize = (uint)Marshal.SizeOf(fontInfo);
		fontInfo.FaceName = fontName;
		fontInfo.dwFontSizeY = fontSize;
		SetCurrentConsoleFontEx(hConsole, false, ref fontInfo);
	}
}
"@
		}
		
		[ConsoleFont]::SetFont("Consolas", 16)
	}
	
	# Настройка размера буфера экрана:
	try {
		$RawUI = $Host.UI.RawUI
		$WindowSize = $RawUI.WindowSize
		$BufferSize = $RawUI.BufferSize
		
		# Настройки ширины и высоты буфера экрана:
		$BufferWidth = [Math]::Max([Math]::Max($BufferSize.Width, 90), $WindowSize.Width)
		$BufferHeight = [Math]::Max([Math]::Max($BufferSize.Height, 9001), $WindowSize.Height)
		
		if ($BufferSize.Width -ne $BufferWidth -or $BufferSize.Height -ne $BufferHeight) {
			$RawUI.BufferSize = New-Object System.Management.Automation.Host.Size($BufferWidth, $BufferHeight)
		}
		
		# Расширение окна до 90 символов:
		$WindowWidth = [Math]::Min([Math]::Max($WindowSize.Width, 90), $RawUI.MaxPhysicalWindowSize.Width)
		if ($WindowWidth -gt $WindowSize.Width) {
			$RawUI.WindowSize = New-Object System.Management.Automation.Host.Size($WindowWidth, $WindowSize.Height)
		}
	} catch { }
}

# Включение UTF-8 по умолчанию:
[Console]::InputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

# Подключение системных сборок для работы с zip-архивами:
Add-Type -AssemblyName System.IO.Compression.FileSystem

# Определение переменной для кэширования списка из Files/AppsList.txt:
$script:RepoParsedList = $null

# Определение переменной для кэширования названий популярных приложений по ID:
$script:RepoNames = @{}

# Определение переменных для кэширования пользовательского списка приложений:
$script:CustomListCache = @()
$script:CustomListStamp = $null

# Определение переменных для кэширования сохраненных ID версий по версиям iOS:
$script:CustomIOSMapCache = $null
$script:CustomIOSMapStamp = $null

# Определение переменной для кэширования метаданных ipa файлов:
$script:IPAMetadataCache = @{}

# Определение переменной для хранения выбранных версий приложений при загрузке на нескольких аккаунтах:
$script:VersionSelections = @{}

# Определение переменной для прокси-сервера:
$script:SystemProxyUrl = $null

# Определение переменной для кэширования списков файлов в папке с ipatool:
$script:BinaryFiles = @{}

# Локализация:
$LangStrings = @{
	"RU" = @{
		"AccountAdd" = "Добавить аккаунт"
		"AccountAppsListLoad" = "Загрузка списка приложений из истории покупок аккаунта Apple.`nЭто может занять некоторое время..."
		"AccountAppsListMenu" = "2. Список приложений из истории покупок аккаунта Apple (Files/AppsListAccount.txt)"
		"AccountAppsListUpdate" = "Обновление списка приложений из истории покупок аккаунта Apple (с {0} года).`nЭто может занять некоторое время..."
		"AccountCurrent" = "(текущий аккаунт)"
		"AccountLoggedOut" = "Выполнен выход из аккаунта Apple: {0}"
		"AccountLogoutMenuTitle" = "Выберите аккаунт Apple для выхода"
		"AccountMenu1" = "1. Добавить аккаунт"
		"AccountMenu2" = "2. Сменить аккаунт"
		"AccountMenu3" = "3. Выйти из аккаунта Apple"
		"AccountMenuTitle" = "Операции с аккаунтом Apple"
		"AccountSwitchMenuTitle" = "Выберите аккаунт Apple для перехода"
		"AskAppNumDownload" = "Введите порядковые номера (№) приложений для загрузки"
		"AskAppNumPurchase" = "Введите порядковые номера (№) приложений для покупки"
		"AskAppSearch" = "Введите название приложения, ID или ссылку с ID"
		"AskDeviceNum" = "Введите порядковые номера (№) устройств для установки"
		"AskDeviceNumApps" = "Введите порядковый номер (№) устройства для получения списка приложений"
		"AskFileNum" = "Введите порядковые номера (№) файлов для установки"
		"AskVersionsDownloadNum" = "Введите порядковые номера (№) версий для загрузки"
		"AskVersionsListNum" = "Введите порядковые номера (№) ID версий или ID версий для отображения версий"
		"AuthData" = "Данные текущего аккаунта:"
		"AuthFail" = "Вход в аккаунт Apple не выполнен."
		"AuthSuccess" = "Вход в аккаунт Apple выполнен."
		"BatchAccountsAll" = "Все аккаунты"
		"BatchAccountsTitleDownload" = "Выберите аккаунты для загрузки"
		"BatchAccountsTitlePurchase" = "Выберите аккаунты для покупки"
		"BatchHintAccounts" = "Доступен выбор нескольких аккаунтов, например, при вводе: 1 2 и/или 3-5."
		"BatchHintDownload" = "Доступна загрузка нескольких приложений, например, при вводе: 1 2 и/или 3-5."
		"BatchHintInstallApps" = "Доступна установка нескольких приложений, например, при вводе: 1 2 и/или 3-5."
		"BatchHintInstallDevices" = "Доступна установка на несколько устройств, например, при вводе: 1 2 и/или 3-5."
		"BatchHintPurchase" = "Доступна покупка нескольких приложений, например, при вводе: 1 2 и/или 3-5."
		"BatchHintVersionIDs" = "Доступен выбор нескольких ID версий приложения, например, при вводе: 1 2 и/или 3-5."
		"BatchHintVersions" = "Доступна загрузка нескольких версий приложения, например, при вводе: 1 2 и/или 3-5."
		"CancelStep" = "(0: Возврат в главное меню):"
		"CustomAppsListMenu" = "3. Пользовательский список приложений (Files/AppsListCustom.txt)"
		"CustomAppsListMenu5" = "5. Пользовательский список приложений (Files/AppsListCustom.txt)"
		"CustomIOSListMenu" = "6. Список версий приложений для определенной iOS"
		"CustomIOSMenuItem" = "iOS {0}.x"
		"CustomIOSMenuTitle" = "Выберите версию iOS"
		"DebugEnabled" = "Режим разработчика включен."
		"DebugDisabled" = "Режим разработчика отключен."
		"DeviceAppsListLoad" = "Получение списка приложений, установленных на устройстве..."
		"DeviceAppsListMenu" = "3. Список приложений, установленных на устройстве"
		"DownloaderMenu1" = "1. Поиск приложений по названию, ID или ссылке с ID и покупка (без загрузки)"
		"DownloaderMenu2" = "2. Поиск приложений по названию, ID или ссылке с ID и загрузка последней версии"
		"DownloaderMenu3" = "3. Поиск приложений по названию, ID или ссылке с ID и загрузка (с выбором версии)"
		"DownloaderMenu4" = "4. Выбор готового списка приложений и покупка (без загрузки)"
		"DownloaderMenu5" = "5. Выбор готового списка приложений и загрузка последней версии"
		"DownloaderMenu6" = "6. Выбор готового списка приложений и загрузка (с выбором версии)"
		"DownloaderMenu7" = "7. Проверка минимальной версии iOS для приложений в папке Apps"
		"DownloaderMenu8" = "8. Установка приложений из папки Apps"
		"DownloaderMenu9" = "9. Операции с аккаунтом Apple (добавление, смена, выход)"
		"DownloaderMenu10" = "10. Включить/отключить режим разработчика"
		"DownloaderMenu11" = "11. Поблагодарить разработчика"
		"DownloaderMenu12" = "12. Сменить язык (Change Language)"
		"DownloaderMenu13" = "13. Выйти из скрипта"
		"ErrorAppsListAccountLoad" = "Ошибка: Не удалось получить список приложений из истории покупок аккаунта Apple."
		"ErrorAppsListAccountUpdate" = "Ошибка: Не удалось обновить список приложений из истории покупок аккаунта Apple.`nПоказан ранее сохраненный список."
		"ErrorAppsListCustomEmpty" = "Ошибка: Пользовательский список приложений пуст.`nДобавьте приложения в Files/AppsListCustom.txt"
		"ErrorAppsListLoad" = "Ошибка: Не удалось загрузить список приложений."
		"ErrorAuthCheck" = "Ошибка: Не удалось подтвердить вход в аккаунт Apple."
		"ErrorDeviceAppsRead" = "Ошибка: Не удалось получить список приложений, установленных на устройстве."
		"ErrorDeviceOSVersionTooLow" = "Ошибка: Версия iOS на устройстве ({0}) ниже минимальной версии iOS приложения ({1})."
		"ErrorDownloadFiles" = "Ошибка: Не удалось загрузить файл:"
		"ErrorInstallipa" = "Ошибка: Не удалось установить/обновить приложение."
		"ErrorInvalidInput" = "Ошибка: Неверный ввод."
		"ErrorMissingFiles" = "Ошибка: Следующие файлы не найдены:"
		"ErrorNoApps" = "Ошибка: В папке Apps отсутствуют приложения."
		"ErrorNoAppsFound" = "Ошибка: Приложения не найдены."
		"ErrorNoDevices" = "Ошибка: Подключенные устройства не найдены.`nПодключите устройство и подтвердите доверие компьютеру."
		"ErrorNoOtherAccounts" = "Ошибка: Других аккаунтов Apple не найдено."
		"ErrorNoVersionsFound" = "Ошибка: Версии приложения не найдены."
		"ErrorOpenUrl" = "Ошибка: Не удалось открыть страницу."
		"ErrorUnsupportedArch" = "Ошибка: Для вашей системы и архитектуры нет файлов в папке MainApp ({0}).`nДоступные сборки: {1}"
		"ErrorUpdateCheck" = "Ошибка: Не удалось проверить наличие обновлений."
		"FileName" = "Имя файла:"
		"FileSaved" = "Готово. Файл сохранен в папку Apps."
		"HeaderAppID" = "ID:"
		"HeaderAppName" = "Название:"
		"HeaderBundleID" = "Bundle ID:"
		"HeaderDeviceiOS" = "Версия iOS:"
		"HeaderDeviceName" = "Имя устройства:"
		"HeaderKind" = "Вид:"
		"HeaderMinIOS" = "Мин. версия iOS:"
		"HeaderMinPlatformVersion" = "Мин. версия {0}:"
		"HeaderNum" = "№"
		"HeaderPurchaseDate" = "Дата покупки:"
		"HeaderReleaseDate" = "Дата выхода:"
		"HeaderVersion" = "Версия:"
		"HeaderVersionID" = "ID версии:"
		"InstallApp" = "Установка:"
		"InstallDevice" = "Устройство:"
		"InstallerMenu1" = "1. Проверка минимальной версии iOS для приложений в папке Apps"
		"InstallerMenu2" = "2. Установка приложений из папки Apps"
		"InstallerMenu3" = "3. Включить/отключить режим разработчика"
		"InstallerMenu4" = "4. Поблагодарить разработчика"
		"InstallerMenu5" = "5. Перейти в режим IPA_Downloader (загрузка и установка приложений)"
		"InstallerMenu6" = "6. Сменить язык (Change Language)"
		"InstallerMenu7" = "7. Выйти из скрипта"
		"LanguageChanged" = "Язык успешно изменен на русский."
		"LanguageMenu1" = "1. Русский"
		"LanguageMenu2" = "2. English"
		"LanguageMenuTitle" = "Выберите язык (Select language):"
		"Link" = "Ссылка:"
		"ListMenuTitle" = "Выберите список для отображения"
		"LoadingVersionsIDList" = "Загрузка списка ID версий приложения.`nЭто может занять некоторое время..."
		"LoggedOut" = "Выполнен выход из аккаунта Apple."
		"LoginMenu1" = "1. Войти в аккаунт Apple"
		"LoginMenu2" = "2. Перейти в режим IPA_Installer (только установка приложений)"
		"LoginMenu3" = "3. Включить/отключить режим разработчика"
		"LoginMenu4" = "4. Поблагодарить разработчика"
		"LoginMenu5" = "5. Сменить язык (Change Language)"
		"LogoutAllAccounts" = "Выйти из всех аккаунтов Apple и сбросить настройки скрипта"
		"Menu1Yes" = "1. Да"
		"Menu2No" = "2. Нет"
		"MenuTitle" = "Введите команду:"
		"MinPlatformVersion" = "Минимальная версия {0} для установки:"
		"NotPurchasedAppsListMenu" = "2. Список популярных приложений, не приобретенных скриптом"
		"PlaceholderAppsListMenu" = "4. Список сгруженных приложений, установленных на устройстве"
		"PopularAppsListMenu" = "1. Список популярных приложений (Files/AppsList.txt)"
		"ProxyUsed" = "Используется системный прокси-сервер:"
		"SelectedApp" = "Выбрано приложение:"
		"SelectedVersion" = "Выбрана версия:"
		"SelectedVersionsList" = "Выбраны следующие версии:"
		"TipJar" = "Спасибо за поддержку!"
		"UpdateAvailableTitle" = "Доступно обновление (версия {0}).`nПерейти на страницу репозитория для загрузки обновления?"
		"VersionsListLoad" = "Загрузка списка версий приложения.`nЭто может занять некоторое время..."
	}
	"EN" = @{
		"AccountAdd" = "Add account"
		"AccountAppsListLoad" = "Loading the list of apps from the Apple account's purchase history.`nThis may take some time..."
		"AccountAppsListMenu" = "2. List of apps from the Apple account purchase history (Files/AppsListAccount.txt)"
		"AccountAppsListUpdate" = "Updating the list of apps from the Apple account purchase history (since {0}).`nThis may take some time..."
		"AccountCurrent" = "(current account)"
		"AccountLoggedOut" = "Successfully logged out of Apple account: {0}"
		"AccountLogoutMenuTitle" = "Select Apple account to sign out of"
		"AccountMenu1" = "1. Add account"
		"AccountMenu2" = "2. Switch account"
		"AccountMenu3" = "3. Sign out of Apple account"
		"AccountMenuTitle" = "Apple account operations"
		"AccountSwitchMenuTitle" = "Select Apple account to switch to"
		"AskAppNumDownload" = "Enter index numbers (#) of apps to download"
		"AskAppNumPurchase" = "Enter index numbers (#) of apps to purchase"
		"AskAppSearch" = "Enter app name, IDs or link with ID"
		"AskDeviceNum" = "Enter index numbers (#) of devices to install on"
		"AskDeviceNumApps" = "Enter index number (#) of the device to get the apps list"
		"AskFileNum" = "Enter index numbers (#) of files to install"
		"AskVersionsDownloadNum" = "Enter index numbers (#) of app versions to download"
		"AskVersionsListNum" = "Enter index numbers (#) of version IDs or version IDs to display app versions"
		"AuthData" = "Account details:"
		"AuthFail" = "Not authenticated with Apple account."
		"AuthSuccess" = "Apple account login successful."
		"BatchAccountsAll" = "All accounts"
		"BatchAccountsTitleDownload" = "Select accounts for download"
		"BatchAccountsTitlePurchase" = "Select accounts for purchase"
		"BatchHintAccounts" = "Selecting multiple accounts is available, for example, by entering: 1 2 and/or 3-5."
		"BatchHintDownload" = "Downloading multiple apps is available, for example, by entering: 1 2 and/or 3-5."
		"BatchHintInstallApps" = "Installing multiple apps is available, for example, by entering: 1 2 and/or 3-5."
		"BatchHintInstallDevices" = "Installing on multiple devices is available, for example, by entering: 1 2 and/or 3-5."
		"BatchHintPurchase" = "Purchasing multiple apps is available, for example, by entering: 1 2 and/or 3-5."
		"BatchHintVersionIDs" = "Selecting multiple app version IDs is available, for example, by entering: 1 2 and/or 3-5."
		"BatchHintVersions" = "Downloading multiple app versions is available, for example, by entering: 1 2 and/or 3-5."
		"CancelStep" = "(0: Return to main menu):"
		"CustomAppsListMenu" = "3. Custom apps list (Files/AppsListCustom.txt)"
		"CustomAppsListMenu5" = "5. Custom apps list (Files/AppsListCustom.txt)"
		"CustomIOSListMenu" = "6. List of app versions for a specific iOS"
		"CustomIOSMenuItem" = "iOS {0}.x"
		"CustomIOSMenuTitle" = "Choose iOS version"
		"DebugEnabled" = "Developer mode enabled."
		"DebugDisabled" = "Developer mode disabled."
		"DeviceAppsListLoad" = "Getting the list of apps installed on the device..."
		"DeviceAppsListMenu" = "3. List of apps installed on the device"
		"DownloaderMenu1" = "1. Search for apps by name, ID or link with ID and purchase (without downloading)"
		"DownloaderMenu2" = "2. Search for apps by name, ID or link with ID and download the latest version"
		"DownloaderMenu3" = "3. Search for apps by name, ID or link with ID and download (with version selection)"
		"DownloaderMenu4" = "4. Select a prepared app list and purchase (without downloading)"
		"DownloaderMenu5" = "5. Select a prepared app list and download the latest version"
		"DownloaderMenu6" = "6. Select a prepared app list and download (with version selection)"
		"DownloaderMenu7" = "7. Check the minimum iOS version for apps in the Apps folder"
		"DownloaderMenu8" = "8. Install apps from the Apps folder"
		"DownloaderMenu9" = "9. Apple account operations (add, switch, sign out)"
		"DownloaderMenu10" = "10. Enable/disable developer mode"
		"DownloaderMenu11" = "11. Thank the developer"
		"DownloaderMenu12" = "12. Change Language (Сменить язык)"
		"DownloaderMenu13" = "13. Exit the script"
		"ErrorAppsListAccountLoad" = "Error: Failed to retrieve list of apps from the Apple account purchase history."
		"ErrorAppsListAccountUpdate" = "Error: Failed to update the list of apps from the Apple account purchase history.`nShowing the previously saved list."
		"ErrorAppsListCustomEmpty" = "Error: Custom apps list is empty.`nAdd apps to the Files/AppsListCustom.txt file."
		"ErrorAppsListLoad" = "Error: Failed to load apps list."
		"ErrorAuthCheck" = "Error: Failed to verify the Apple account login."
		"ErrorDeviceAppsRead" = "Error: Failed to get the list of apps installed on the device."
		"ErrorDeviceOSVersionTooLow" = "Error: The iOS version on the device ({0}) is lower than the minimum iOS version required by the app ({1})."
		"ErrorDownloadFiles" = "Error: Failed to download file:"
		"ErrorInstallipa" = "Error: Failed to install/upgrade the app."
		"ErrorInvalidInput" = "Error: Invalid input."
		"ErrorMissingFiles" = "Error: Following files were not found:"
		"ErrorNoApps" = "Error: No apps found in the Apps folder."
		"ErrorNoAppsFound" = "Error: No apps found."
		"ErrorNoDevices" = "Error: No connected devices found.`nConnect a device and trust this computer."
		"ErrorNoOtherAccounts" = "Error: No other Apple accounts found."
		"ErrorNoVersionsFound" = "Error: No app versions found."
		"ErrorOpenUrl" = "Error: Failed to open the page."
		"ErrorUnsupportedArch" = "Error: No files for your system and architecture in the MainApp folder ({0}).`nAvailable builds: {1}"
		"ErrorUpdateCheck" = "Error: Failed to check for updates."
		"FileName" = "File name:"
		"FileSaved" = "Done. File saved to the Apps folder."
		"HeaderAppID" = "ID:"
		"HeaderAppName" = "Name:"
		"HeaderBundleID" = "Bundle ID:"
		"HeaderDeviceiOS" = "iOS version:"
		"HeaderDeviceName" = "Device Name:"
		"HeaderKind" = "Kind:"
		"HeaderMinIOS" = "Min. iOS version:"
		"HeaderMinPlatformVersion" = "Min. {0} version:"
		"HeaderNum" = "#"
		"HeaderPurchaseDate" = "Purchase date:"
		"HeaderReleaseDate" = "Release date:"
		"HeaderVersion" = "Version:"
		"HeaderVersionID" = "Version ID:"
		"InstallApp" = "Installing:"
		"InstallDevice" = "Device:"
		"InstallerMenu1" = "1. Check the minimum iOS version for apps in the Apps folder"
		"InstallerMenu2" = "2. Install apps from the Apps folder"
		"InstallerMenu3" = "3. Enable/disable developer mode"
		"InstallerMenu4" = "4. Thank the developer"
		"InstallerMenu5" = "5. Switch to IPA_Downloader mode (download and install apps)"
		"InstallerMenu6" = "6. Change Language (Сменить язык)"
		"InstallerMenu7" = "7. Exit the script"
		"LanguageChanged" = "Language successfully changed to English."
		"LanguageMenu1" = "1. Русский"
		"LanguageMenu2" = "2. English"
		"LanguageMenuTitle" = "Выберите язык (Select language):"
		"Link" = "Link:"
		"ListMenuTitle" = "Select list to display"
		"LoadingVersionsIDList" = "Loading list of app version IDs.`nThis may take some time..."
		"LoggedOut" = "Successfully logged out of Apple account."
		"LoginMenu1" = "1. Sign in to Apple account"
		"LoginMenu2" = "2. Switch to IPA_Installer mode (install apps only)"
		"LoginMenu3" = "3. Enable/disable developer mode"
		"LoginMenu4" = "4. Thank the developer"
		"LoginMenu5" = "5. Change Language (Сменить язык)"
		"LogoutAllAccounts" = "Sign out of all Apple accounts and reset script settings"
		"Menu1Yes" = "1. Yes"
		"Menu2No" = "2. No"
		"MenuTitle" = "Enter a command:"
		"MinPlatformVersion" = "Minimum {0} version required to install:"
		"NotPurchasedAppsListMenu" = "2. List of popular apps not purchased by the script"
		"PlaceholderAppsListMenu" = "4. List of offloaded apps installed on the device"
		"PopularAppsListMenu" = "1. Popular apps list (Files/AppsList.txt)"
		"ProxyUsed" = "Using the system proxy server:"
		"SelectedApp" = "Selected app:"
		"SelectedVersion" = "Selected version:"
		"SelectedVersionsList" = "Selected versions:"
		"TipJar" = "Thanks for your support!"
		"UpdateAvailableTitle" = "Update available (version {0}).`nOpen the repository page to download the update?"
		"VersionsListLoad" = "Loading the list of app versions.`nThis may take some time..."
	}
}

# Функция разделителя:
function Separator {
	Write-Host "==============================================================================" -ForegroundColor Green
}

# Определение регулярных выражений для ускорения рендеринга таблиц:
$script:reANSI = New-Object System.Text.RegularExpressions.Regex('\x1b\[[0-9;]*[a-zA-Z]')
$script:reSpaces = New-Object System.Text.RegularExpressions.Regex('[\u00A0\u2000-\u200A\u202F\u205F\u3000]')
$script:reDashes = New-Object System.Text.RegularExpressions.Regex('[\u2010-\u2015]')
$script:reHidden = New-Object System.Text.RegularExpressions.Regex('[\u200B-\u200F\u202A-\u202E\u2060\uFEFF\u00AD\p{Cc}\p{Cf}]')
$script:reWide = New-Object System.Text.RegularExpressions.Regex('[\u1100-\u115F\u2E80-\uA4CF\uAC00-\uD7A3\uF900-\uFAFF\uFF01-\uFF60]')
$script:reSurrogates = New-Object System.Text.RegularExpressions.Regex('[\uD800-\uDBFF][\uDC00-\uDFFF]')
$script:reUnsafe = New-Object System.Text.RegularExpressions.Regex('[^\u0020-\u007E\u00A0-\u017F\u0400-\u045F\u0490\u0491\u2013\u2014\u2018-\u201E\u2022\u2026\u2116\u20AC\u2122]')
$script:reAscii = New-Object System.Text.RegularExpressions.Regex('^[\x20-\x7E]*\z')

# Определение консоли Windows 7, 8 и 8.1:
$script:LegacyConsole = $IsWin -and ([Environment]::OSVersion.Version.Major -lt 10)

# Функция вывода данных в виде таблицы:
function Out-Table {
	param (
		[array]$Data,
		[Parameter(Mandatory = $true)][string[]]$Headers,
		[Parameter(Mandatory = $true)][string[]]$Properties
	)
	
	if (-not $Data -or $Data.Count -eq 0) { return }
	
	# Очистка и измерение ячеек:
	function Get-CellInfo([string]$Text) {
		if ([string]::IsNullOrEmpty($Text)) { return @{ Text = ""; Width = 0 } }
		
		# Игнорирование замены строк из символов ASCII:
		if ($script:reAscii.IsMatch($Text)) { return @{ Text = $Text; Width = $Text.Length } }
		
		# Замена текста для корректного отображения:
		$CleanText = $script:reANSI.Replace($Text, '')
		$CleanText = $script:reSpaces.Replace($CleanText, ' ')
		$CleanText = $script:reDashes.Replace($CleanText, '-')
		$CleanText = $script:reHidden.Replace($CleanText, '')
		$CleanText = $CleanText.Normalize([System.Text.NormalizationForm]::FormC)
		
		# Замена знаков, которые не отображаются в консоли Windows 7, 8 и 8.1, на знак "?":
		if ($script:LegacyConsole) {
			$CleanText = $script:reSurrogates.Replace($CleanText, '?')
			$CleanText = $script:reUnsafe.Replace($CleanText, '?')
		}
		
		# Расчет ширины:
		$VisualWidth = $CleanText.Length + $script:reWide.Matches($CleanText).Count
		
		return @{ Text = $CleanText; Width = $VisualWidth }
	}
	
	# Определение количества колонок:
	$ColumnCount = $Properties.Count
	
	# Обработка заголовков таблицы:
	$CleanHeaders = New-Object System.Collections.Generic.List[object]
	$ColWidths = New-Object 'int[]' $ColumnCount
	for ($ColumnIndex = 0; $ColumnIndex -lt $ColumnCount; $ColumnIndex++) {
		$HeaderText = if ($ColumnIndex -lt $Headers.Count) { "$($Headers[$ColumnIndex])" } else { "" }
		$HeaderInfo = Get-CellInfo $HeaderText
		$CleanHeaders.Add($HeaderInfo)
		$ColWidths[$ColumnIndex] = $HeaderInfo.Width
	}
	
	# Обработка данных:
	$CleanRows = New-Object System.Collections.Generic.List[object]
	foreach ($Row in $Data) {
		$Cells = New-Object System.Collections.Generic.List[object]
		for ($ColumnIndex = 0; $ColumnIndex -lt $Properties.Count; $ColumnIndex++) {
			$CellInfo = Get-CellInfo "$($Row.($Properties[$ColumnIndex]))"
			
			# Обновление ширины колонки:
			if ($CellInfo.Width -gt $ColWidths[$ColumnIndex]) {
				$ColWidths[$ColumnIndex] = $CellInfo.Width
			}
			$Cells.Add($CellInfo)
		}
		# Добавление списка ячеек:
		$CleanRows.Add($Cells)
	}
	
	# Формирование элементов рамок:
	$BorderParts = foreach ($ColWidth in $ColWidths) { "─" * ($ColWidth + 2) }
	$LineTop = "┌" + ($BorderParts -join "┬") + "┐"
	$LineSep = "├" + ($BorderParts -join "┼") + "┤"
	$LineBottom = "└" + ($BorderParts -join "┴") + "┘"
	
	# Сборка готовой строки:
	function Build-Row($CellsInfo) {
		$FormattedCells = for ($ColumnIndex = 0; $ColumnIndex -lt $CellsInfo.Count; $ColumnIndex++) {
			$Cell = $CellsInfo[$ColumnIndex]
			$PadCount = [Math]::Max(0, $ColWidths[$ColumnIndex] - $Cell.Width)
			" " + $Cell.Text + (" " * $PadCount) + " "
		}
		return "│" + ($FormattedCells -join "│") + "│"
	}
	
	# Итоговый вывод по частям:
	$Output = New-Object System.Text.StringBuilder
	
	function Add-OutputLine($Line) {
		if ($Output.Length -gt 0) { $null = $Output.Append("`n") }
		$null = $Output.Append($Line)
		
		if ($Output.Length -ge 8000) {
			Write-Host $Output.ToString()
			$null = $Output.Clear()
		}
	}
	
	Add-OutputLine $LineTop
	Add-OutputLine (Build-Row $CleanHeaders)
	Add-OutputLine $LineSep
	
	for ($RowIndex = 0; $RowIndex -lt $CleanRows.Count; $RowIndex++) {
		Add-OutputLine (Build-Row $CleanRows[$RowIndex])
	}
	
	Add-OutputLine $LineBottom
	
	# Вывод последней части:
	if ($Output.Length -gt 0) {
		Write-Host $Output.ToString()
	}
}

# Функция ограничения длины текста в таблицах:
function Get-ShortText {
	param ([string]$Text)
	
	$TextInfo = [System.Globalization.StringInfo]::new($Text)
	if ($TextInfo.LengthInTextElements -gt 40) {
		return $TextInfo.SubstringByTextElements(0, 39) + "…"
	}
	
	return $Text
}

# Функция перевода текста:
function Get-Lang($Key) {
	return $LangStrings[$script:CurrentLang][$Key]
}

# Функция вывода ошибки:
function Show-Error {
	param ([string]$Key)
	Separator
	Write-Host (Get-Lang $Key) -ForegroundColor DarkRed
}

# Определение переменной для хранения текущего аккаунта Apple:
$script:CurrentAppleAccount = "UnknownAccount"

# Определение переменной для хранения имени владельца текущего аккаунта Apple:
$script:CurrentAppleAccountName = ""

# Определение переменной для хранения storefront текущего аккаунта Apple:
$script:CurrentAppleAccountStorefront = ""

# Функция получения текущего аккаунта Apple:
function Get-Current-AppleAccount {
	# Запрос данных аккаунта:
	$AuthInfo = Invoke-ipatool auth info 2>$null | Out-String
	
	# Удаление ANSI-кодов из данных аккаунта:
	$CleanAuthInfo = $script:reANSI.Replace($AuthInfo, '')
	
	# Проверка успешной авторизации через ipatool auth info:
	$script:AuthSuccess = ($CleanAuthInfo -match 'success=true')
	
	# Получение имени владельца и storefront аккаунта:
	$script:CurrentAppleAccountName = if ($CleanAuthInfo -match '(?m)email=\S+\s+name=(.*?)(?=\s+\w+=|\s*$)') { $Matches[1].Trim() } else { "" }
	
	# Поиск storefront в строке с email и во всех остальных данных аккаунта:
	$script:CurrentAppleAccountStorefront = if ($CleanAuthInfo -match '(?m)email=.*?\bstorefront="?([^\s"]+)') { $Matches[1] } elseif ($CleanAuthInfo -match '\bstorefront="?([^\s"]+)') { $Matches[1] } else { "" }
	
	# Получение адреса аккаунта:
	$script:CurrentAppleAccount = if ($CleanAuthInfo -match 'email=(\S+)') { $Matches[1] } else { "UnknownAccount" }
}

# Функция запроса пункта меню:
function Read-MenuChoice {
	param (
		[string]$MenuText,
		[int]$OptionsCount,
		[switch]$AllowCancel
	)
	
	while ($true) {
		$Choice = Read-InputLine -Prompt $MenuText
		
		# Отмена или завершение работы при закрытом потоке ввода:
		if ($null -eq $Choice) {
			if ($AllowCancel) { return '0' }
			exit
		}
		
		if ($AllowCancel -and $Choice -eq '0') { return '0' }
		
		# Проверка числа:
		$ChoiceNumber = 0
		if (($Choice -match '^[1-9][0-9]*$') -and ([int]::TryParse($Choice, [ref]$ChoiceNumber)) -and ($ChoiceNumber -le $OptionsCount)) {
			return $Choice
		}
		
		Show-Error "ErrorInvalidInput"
		Separator
	}
}

# Функция формирования текста меню:
function Format-MenuText {
	param (
		[string]$Title,
		[string[]]$Items
	)
	
	return ((@($Title) + $Items) -join "`n") + "`n"
}

# Функция получения имени приложения по ID:
function Resolve-AppDisplayName {
	param ([string]$AppID)
	$RepoName = Get-Repo-AppName -AppID $AppID
	return @{
		Display = if ([string]::IsNullOrWhiteSpace($RepoName)) { $AppID } else { $RepoName }
		Final = if ([string]::IsNullOrWhiteSpace($RepoName)) { "Unknown" } else { $RepoName }
	}
}

# Функция входа в аккаунт Apple:
function Connect-AppleAccount {
	# Скрытие баннера с текущим режимом работы и версией скрипта при первой попытке авторизации:
	$FirstAttempt = $true
	
	while (!(Test-Path -LiteralPath $LoginFilePath)) {
		# Вывод баннера с текущим режимом работы и версией скрипта при повторных попытках авторизации:
		if (-not $FirstAttempt) {
			Show-ModeBanner
		} else {
			$FirstAttempt = $false
		}
		
		Separator
		Write-Host (Get-Lang "AuthFail")
		
		# Запрос аккаунта Apple и пароля:
		Invoke-ipatool auth login
		
		# Авторизация пройдена:
		if ($LASTEXITCODE -eq 0) {
			# Создание пустого файла login для фиксации успешной авторизации:
			New-Item -Path $LoginFilePath -ItemType File -Force | Out-Null
			
			# Сохранение keychain-passphrase с шифрованием после успешного входа:
			if ($IsWin -and !([string]::IsNullOrEmpty($script:Kp))) {
				$KeychainFilePath = Join-Path -Path $ipatoolHomePath -ChildPath "keychain-passphrase"
				$SecureKp = ConvertTo-SecureString -String $script:Kp -AsPlainText -Force
				$SecureKp | ConvertFrom-SecureString | Set-Content -LiteralPath $KeychainFilePath -Force
			}
		} else {
			# Удаление файлов авторизации:
			Clear-ActiveAccountFiles
		}
	}
	Get-Current-AppleAccount
	
	# Удаление ранее сохраненной папки аккаунта:
	$OldAccountFolderPath = Join-Path -Path $ipatoolHomePath -ChildPath $script:CurrentAppleAccount
	if ($OldAccountFolderPath -ne $ipatoolHomePath -and (Test-Path -LiteralPath $OldAccountFolderPath)) {
		Remove-Item -LiteralPath $OldAccountFolderPath -Recurse -Force -ErrorAction SilentlyContinue
	}
}

# Функция получения списка сохраненных аккаунтов Apple:
function Get-SavedAppleAccounts {
	if (!(Test-Path -LiteralPath $ipatoolHomePath)) { return @() }
	
	return @(Get-ChildItem -LiteralPath $ipatoolHomePath -Directory -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object { $_.Name })
}

# Функция удаления файла adi-state из папок сохраненных аккаунтов:
function Remove-SavedAccountsAdiState {
	foreach ($Account in @(Get-SavedAppleAccounts)) {
		$AdiStatePath = Join-Path -Path (Join-Path -Path $ipatoolHomePath -ChildPath $Account) -ChildPath $AdiStateFileName
		Remove-Item -LiteralPath $AdiStatePath -Force -ErrorAction SilentlyContinue
	}
}

# Функция чтения значения из файла в папке сохраненного аккаунта:
function Read-SavedAccountValue {
	param (
		[string]$Account,
		[string]$FileName
	)
	
	$FilePath = Join-Path -Path (Join-Path -Path $ipatoolHomePath -ChildPath $Account) -ChildPath $FileName
	if (!(Test-Path -LiteralPath $FilePath)) { return "" }
	
	return "$(Get-Content -LiteralPath $FilePath -Raw -Encoding UTF8)".Trim()
}

# Функция формирования названия аккаунта Apple с именем владельца и storefront:
function Get-AppleAccountTitle {
	param (
		[string]$Account,
		[switch]$WithStorefront
	)
	
	if ($Account -eq $script:CurrentAppleAccount) {
		# Имя владельца и storefront текущего аккаунта:
		$Name = $script:CurrentAppleAccountName
		$Storefront = $script:CurrentAppleAccountStorefront
	} else {
		# Чтение имени владельца и storefront из папки сохраненного аккаунта:
		$Name = Read-SavedAccountValue -Account $Account -FileName $AccountNameFileName
		$Storefront = Read-SavedAccountValue -Account $Account -FileName $AccountStorefrontFileName
	}
	
	# Формирование названия аккаунта с именем владельца:
	$Title = if ([string]::IsNullOrWhiteSpace($Name)) { $Account } else { "$Account ($Name)" }
	
	# Добавление storefront перед названием аккаунта:
	if ($WithStorefront -and ![string]::IsNullOrWhiteSpace($Storefront)) { return "${Storefront}: $Title" }
	
	return $Title
}

# Функция сохранения файлов авторизации текущего аккаунта в папку с названием аккаунта:
function Save-ActiveAccountFiles {
	param ([string]$Account)
	
	$AccountFolderPath = Join-Path -Path $ipatoolHomePath -ChildPath $Account
	$null = New-Item -Path $AccountFolderPath -ItemType Directory -Force
	
	foreach ($FileName in $AuthFileNames) {
		$SourcePath = Join-Path -Path $ipatoolHomePath -ChildPath $FileName
		if (Test-Path -LiteralPath $SourcePath) {
			Move-Item -LiteralPath $SourcePath -Destination $AccountFolderPath -Force
		}
	}
	
	# Сохранение имени владельца аккаунта в папку:
	if (![string]::IsNullOrWhiteSpace($script:CurrentAppleAccountName)) {
		Set-Content -LiteralPath (Join-Path -Path $AccountFolderPath -ChildPath $AccountNameFileName) -Value $script:CurrentAppleAccountName -Encoding UTF8 -Force
	}
	
	# Сохранение storefront аккаунта в папку:
	if (![string]::IsNullOrWhiteSpace($script:CurrentAppleAccountStorefront)) {
		Set-Content -LiteralPath (Join-Path -Path $AccountFolderPath -ChildPath $AccountStorefrontFileName) -Value $script:CurrentAppleAccountStorefront -Encoding UTF8 -Force
	}
}

# Функция возврата файлов авторизации сохраненного аккаунта из папки с названием аккаунта в .ipatool:
function Restore-SavedAccountFiles {
	param ([string]$Account)
	
	$AccountFolderPath = Join-Path -Path $ipatoolHomePath -ChildPath $Account
	
	foreach ($FileName in $AuthFileNames) {
		$SourcePath = Join-Path -Path $AccountFolderPath -ChildPath $FileName
		if (Test-Path -LiteralPath $SourcePath) {
			Move-Item -LiteralPath $SourcePath -Destination $ipatoolHomePath -Force
		}
	}
	
	# Удаление пустой папки аккаунта:
	Remove-Item -LiteralPath $AccountFolderPath -Recurse -Force -ErrorAction SilentlyContinue
}

# Функция удаления файлов авторизации текущего аккаунта:
function Clear-ActiveAccountFiles {
	foreach ($FileName in $AuthFileNames) {
		Remove-Item -LiteralPath (Join-Path -Path $ipatoolHomePath -ChildPath $FileName) -Force -ErrorAction SilentlyContinue
	}
	
	# Удаление папки .ipatool при отсутствии сохраненных аккаунтов:
	if (@(Get-SavedAppleAccounts).Count -eq 0) {
		Remove-Item -LiteralPath $ipatoolHomePath -Recurse -Force -ErrorAction SilentlyContinue
	}
}

# Функция перехода на сохраненный аккаунт Apple:
function Switch-AppleAccount {
	param ([string]$Account)
	
	# Сохранение файлов текущего аккаунта в папку с названием аккаунта:
	if (Test-Path -LiteralPath $LoginFilePath) {
		Save-ActiveAccountFiles -Account $script:CurrentAppleAccount
	}
	
	# Чтение сохраненных имени владельца и storefront до удаления папки аккаунта:
	$SavedName = Read-SavedAccountValue -Account $Account -FileName $AccountNameFileName
	$SavedStorefront = Read-SavedAccountValue -Account $Account -FileName $AccountStorefrontFileName
	
	# Возврат файлов выбранного аккаунта:
	Restore-SavedAccountFiles -Account $Account
	Get-Current-AppleAccount
	
	# Возврат сохраненных значений при их отсутствии в данных аккаунта:
	if ([string]::IsNullOrWhiteSpace($script:CurrentAppleAccountName)) { $script:CurrentAppleAccountName = $SavedName }
	if ([string]::IsNullOrWhiteSpace($script:CurrentAppleAccountStorefront)) { $script:CurrentAppleAccountStorefront = $SavedStorefront }
}

# Функция выбора сохраненного аккаунта Apple для перехода:
function Select-AppleAccount {
	param ([switch]$AllowCancel)
	
	$Accounts = @(Get-SavedAppleAccounts)
	if ($Accounts.Count -eq 0) {
		Show-Error "ErrorNoOtherAccounts"
		return
	}
	
	$AccountMenuText = "$(Get-Lang 'AccountSwitchMenuTitle')"
	if ($AllowCancel) {
		$AccountMenuText += " $(Get-Lang 'CancelStep')"
	}
	
	$AccountMenuText += "`n"
	$Counter = 1
	foreach ($Account in $Accounts) {
		$AccountMenuText += "$Counter. $(Get-AppleAccountTitle -Account $Account -WithStorefront)`n"
		$Counter++
	}
	
	# Команда добавления аккаунта при отсутствии активного аккаунта:
	$OptionsCount = $Accounts.Count
	$AllowAddAccount = !(Test-Path -LiteralPath $LoginFilePath)
	if ($AllowAddAccount) {
		$AccountMenuText += "$Counter. $(Get-Lang 'AccountAdd')`n"
		$OptionsCount = $Counter
	}
	
	Separator
	$AccountChoice = Read-MenuChoice -MenuText $AccountMenuText -OptionsCount $OptionsCount -AllowCancel:$AllowCancel
	if ($AccountChoice -eq '0') { return }
	
	# Вход в новый аккаунт Apple:
	if ($AllowAddAccount -and [int]$AccountChoice -eq $OptionsCount) {
		Connect-AppleAccount
		return
	}
	
	Switch-AppleAccount -Account $Accounts[[int]$AccountChoice - 1]
}

# Функция восстановления сохраненного аккаунта при запуске:
function Restore-SavedAppleAccountAtStartup {
	while (@(Get-SavedAppleAccounts).Count -gt 0) {
		# Выбор сохраненного аккаунта:
		Select-AppleAccount
		
		# Выход при отсутствии файла login:
		if (!(Test-Path -LiteralPath $LoginFilePath)) { return }
		
		# Продолжение работы при успешной авторизации выбранного аккаунта:
		if ($script:AuthSuccess) { return }
		
		# Удаление файлов авторизации при неудачной проверке авторизации:
		Show-Error "ErrorAuthCheck"
		Clear-ActiveAccountFiles
	}
}

# Функция обработки проблем с авторизацией:
function Resolve-AppleAuthProblem {
	while ($true) {
		Show-Error "ErrorAuthCheck"
		
		# Удаление файлов авторизации нерабочего аккаунта:
		Clear-ActiveAccountFiles
		
		# Возврат к входу в аккаунт Apple при отсутствии других аккаунтов:
		if (@(Get-SavedAppleAccounts).Count -eq 0) { return }
		
		# Выбор другого аккаунта и проверка авторизации:
		Select-AppleAccount
		if ((Test-Path -LiteralPath $LoginFilePath) -and $script:AuthSuccess) { return }
	}
}

# Функция добавления аккаунта Apple:
function Add-AppleAccount {
	$PreviousAccount = $script:CurrentAppleAccount
	
	# Сохранение файлов текущего аккаунта в папку с названием аккаунта:
	Save-ActiveAccountFiles -Account $PreviousAccount
	
	try {
		# Вход в новый аккаунт Apple:
		Connect-AppleAccount
	}
	finally {
		# Возврат предыдущего аккаунта при незавершенном входе:
		if (!(Test-Path -LiteralPath $LoginFilePath)) {
			Clear-ActiveAccountFiles
			Restore-SavedAccountFiles -Account $PreviousAccount
		}
	}
}

# Функция выхода из всех аккаунтов Apple и сброса настроек:
function Reset-AllAppleAccounts {
	Separator
	Write-Host (Get-Lang "LoggedOut")
	Invoke-ipatool auth revoke
	
	# Удаление файлов настроек и папки .ipatool:
	Remove-Item -LiteralPath $SettingsFilePath -Force -ErrorAction SilentlyContinue
	Remove-Item -LiteralPath $ipatoolHomePath -Recurse -Force -ErrorAction SilentlyContinue
	
	# Сброс режима работы:
	$script:WorkMode = $null
}

# Функция выхода из выбранного аккаунта Apple:
function Invoke-AppleAccountLogout {
	# Формирование списка аккаунтов:
	$SavedAccounts = @(Get-SavedAppleAccounts)
	$Accounts = @($script:CurrentAppleAccount) + $SavedAccounts
	
	$AccountMenuText = "$(Get-Lang 'AccountLogoutMenuTitle') $(Get-Lang 'CancelStep')`n"
	$Counter = 1
	foreach ($Account in $Accounts) {
		$CurrentMark = if ($Counter -eq 1) { " $(Get-Lang 'AccountCurrent')" } else { "" }
		$AccountMenuText += "$Counter. $(Get-AppleAccountTitle -Account $Account -WithStorefront)$CurrentMark`n"
		$Counter++
	}
	
	$AccountMenuText += "$Counter. $(Get-Lang 'LogoutAllAccounts')`n"
	
	Separator
	$AccountChoice = Read-MenuChoice -MenuText $AccountMenuText -OptionsCount $Counter -AllowCancel
	if ($AccountChoice -eq '0') { return }
	
	# Выход из аккаунтов Apple и сброс настроек скрипта:
	if ([int]$AccountChoice -eq $Counter -or $Accounts.Count -eq 1) {
		Reset-AllAppleAccounts
		return
	}
	
	$SelectedAccount = $Accounts[[int]$AccountChoice - 1]
	
	# Получение названия выбранного аккаунта до удаления его папки:
	$SelectedAccountTitle = Get-AppleAccountTitle -Account $SelectedAccount
	
	if ($AccountChoice -eq '1') {
		# Выход из текущего аккаунта:
		Separator
		Write-Host ((Get-Lang "AccountLoggedOut") -f $SelectedAccountTitle)
		Invoke-ipatool auth revoke
		Clear-ActiveAccountFiles
		
		# Выбор аккаунта для перехода:
		Select-AppleAccount
	} else {
		# Удаление сохраненного аккаунта:
		Remove-Item -LiteralPath (Join-Path -Path $ipatoolHomePath -ChildPath $SelectedAccount) -Recurse -Force -ErrorAction SilentlyContinue
		Separator
		Write-Host ((Get-Lang "AccountLoggedOut") -f $SelectedAccountTitle)
	}
}

# Функция меню операций с аккаунтом Apple:
function Invoke-AccountMenu {
	Separator
	$AccountMenu = Format-MenuText -Title "$(Get-Lang 'AccountMenuTitle') $(Get-Lang 'CancelStep')" -Items (1..3 | ForEach-Object { Get-Lang "AccountMenu$_" })
	$AccountChoice = Read-MenuChoice -MenuText $AccountMenu -OptionsCount 3 -AllowCancel
	
	switch ($AccountChoice) {
		"1" { Add-AppleAccount }
		"2" { Select-AppleAccount -AllowCancel }
		"3" { Invoke-AppleAccountLogout }
	}
}

# Функция преобразования названия платформы из Info.plist в название для имени файла:
function ConvertTo-PlatformName {
	param ([string]$Name)
	
	$PlatformNames = @{
		iphoneos = "iOS"
		appletvos = "tvOS"
		macosx = "macOS"
		watchos = "watchOS"
		xros = "visionOS"
	}
	
	$PlatformKey = $Name.Trim().ToLowerInvariant()
	if ($PlatformNames.ContainsKey($PlatformKey)) {
		return $PlatformNames[$PlatformKey]
	}
	
	return $null
}

# Функция получения значений ключей из plist:
function Get-PlistValues {
	param (
		[byte[]]$Bytes,
		[string[]]$Keys
	)
	
	# Binary plist:
	if (Test-BinaryPlist -Bytes $Bytes) {
		return (Get-BplistStringValues -Bytes $Bytes -Keys $Keys)
	}
	
	# XML plist:
	$Values = @{}
	$Content = [System.Text.Encoding]::UTF8.GetString($Bytes)
	
	foreach ($Key in $Keys) {
		if ($Key -eq "CFBundleSupportedPlatforms") {
			$Pattern = '<key>' + $Key + '</key>\s*<array>\s*<string>([^<]+)</string>'
		} else {
			$Pattern = '<key>' + $Key + '</key>\s*<string>([^<]+)</string>'
		}
		
		if ($Content -match $Pattern) {
			$Values[$Key] = [System.Net.WebUtility]::HtmlDecode($Matches[1])
		}
	}
	
	return $Values
}

# Функция чтения записи zip-архива в массив байт:
function Read-ZipEntryBytes {
	param ($Entry)
	
	$Stream = $null
	$Memory = $null
	try {
		$Stream = $Entry.Open()
		$Memory = New-Object System.IO.MemoryStream
		$Stream.CopyTo($Memory)
		return ,$Memory.ToArray()
	} finally {
		if ($null -ne $Memory) { $Memory.Dispose() }
		if ($null -ne $Stream) { $Stream.Dispose() }
	}
}

# Функция получения метки изменения файла:
function Get-FileStamp {
	param ([string]$FilePath)
	
	try {
		$FileInfo = New-Object System.IO.FileInfo($FilePath)
		return "$($FileInfo.FullName)|$($FileInfo.Length)|$($FileInfo.LastWriteTimeUtc.Ticks)"
	} catch { return $null }
}

# Функция извлечения метаданных из ipa:
function Get-IPA-Metadata {
	param ([string]$ipaPath)
	if (!(Test-Path -LiteralPath $ipaPath)) { return $null }
	
	# Ключ кэша метаданных:
	$CacheKey = Get-FileStamp -FilePath $ipaPath
	
	# Возврат метаданных из кэша:
	if ($null -ne $CacheKey -and $script:IPAMetadataCache.ContainsKey($CacheKey)) {
		return $script:IPAMetadataCache[$CacheKey]
	}
	
	$Metadata = [PSCustomObject]@{
		MinIOS = "NA"
		Platform = "iOS"
	}
	
	try {
		$Zip = [System.IO.Compression.ZipFile]::OpenRead($ipaPath)
		
		# Поиск Info.plist:
		$PlistEntry = $null
		foreach ($Entry in $Zip.Entries) {
			$EntryName = $Entry.FullName
			$NameLength = $EntryName.Length - 23
			if ($NameLength -ge 1 -and $EntryName.StartsWith("Payload/", [System.StringComparison]::OrdinalIgnoreCase) -and $EntryName.EndsWith(".app/Info.plist", [System.StringComparison]::OrdinalIgnoreCase) -and $EntryName.IndexOf([char]'/', 8, $NameLength) -lt 0) {
				$PlistEntry = $Entry
				break
			}
		}
		
		# Значения из Info.plist:
		$PlistValues = @{}
		if ($PlistEntry) {
			$PlistBytes = Read-ZipEntryBytes -Entry $PlistEntry
			$PlistValues = Get-PlistValues -Bytes $PlistBytes -Keys @("MinimumOSVersion", "DTPlatformName", "CFBundleSupportedPlatforms")
		}
		
		# Минимальная версия iOS из MinimumOSVersion:
		if ($PlistValues.ContainsKey("MinimumOSVersion")) {
			$Metadata.MinIOS = $PlistValues["MinimumOSVersion"]
		}
		
		# Название платформы:
		$PlatformValue = $null
		if ($PlistValues.ContainsKey("DTPlatformName")) {
			$PlatformValue = $PlistValues["DTPlatformName"]
		} elseif ($PlistValues.ContainsKey("CFBundleSupportedPlatforms")) {
			$PlatformValue = $PlistValues["CFBundleSupportedPlatforms"]
		}
		
		if ($PlatformValue) {
			$PlatformName = ConvertTo-PlatformName -Name $PlatformValue
			if ($PlatformName) {
				$Metadata.Platform = $PlatformName
			}
		}
	} catch { return $null }
	finally { if ($null -ne $Zip) { $Zip.Dispose() } }
	
	# Сохранение метаданных в кэше:
	if ($null -ne $CacheKey) {
		$script:IPAMetadataCache[$CacheKey] = $Metadata
	}
	
	return $Metadata
}

# Функция получения ID приложения из iTunesMetadata.plist в ipa:
function Get-IPA-ItemID {
	param ([string]$ipaPath)
	if (!(Test-Path -LiteralPath $ipaPath)) { return $null }
	
	$Zip = $null
	try {
		$Zip = [System.IO.Compression.ZipFile]::OpenRead($ipaPath)
		
		# Поиск iTunesMetadata.plist в корне архива:
		$MetadataEntry = $Zip.GetEntry("iTunesMetadata.plist")
		if ($null -eq $MetadataEntry) { return $null }
		
		# Значение itemId из iTunesMetadata.plist:
		$MetadataBytes = Read-ZipEntryBytes -Entry $MetadataEntry
		$ItemID = Get-ItunesItemId -Bytes $MetadataBytes
		if ($ItemID -match '^\d+$') { return [string]$ItemID }
	} catch { return $null }
	finally { if ($null -ne $Zip) { $Zip.Dispose() } }
	
	return $null
}

# Функция инициализации и кэширования списка из Files/AppsList.txt:
function Initialize-Repo-List {
	if ($null -ne $script:RepoParsedList) { return }
	
	# Чтение локального файла:
	$script:RepoParsedList = @(Read-AppsListFile -FilePath $AppsListPath)
	
	# Формирование словаря названий по ID с приоритетом первой записи:
	$script:RepoNames = @{}
	foreach ($RepoApp in $script:RepoParsedList) {
		if (-not $script:RepoNames.ContainsKey($RepoApp.ID)) {
			$script:RepoNames[$RepoApp.ID] = $RepoApp.Name
		}
	}
}

# Функция создания пустого файла Files/AppsListCustom.txt:
function Initialize-Custom-List-File {
	if (!(Test-Path -LiteralPath $AppsListCustomPath)) {
		try {
			$null = New-Item -Path $AppsListCustomPath -ItemType "File" -Force -ErrorAction Stop
		} catch { }
	}
}

# Функция чтения и парсинга файлов со списками приложений:
function Read-AppsListFile {
	param ([string]$FilePath)
	
	$Result = New-Object System.Collections.Generic.List[object]
	
	try {
		if (!(Test-Path -LiteralPath $FilePath)) { return $Result }
		
		$Raw = Get-Content -LiteralPath $FilePath -Raw -Encoding UTF8 -ErrorAction Stop
		
		if ([string]::IsNullOrWhiteSpace($Raw)) { return $Result }
		
		foreach ($Line in ($Raw -split "`r?`n")) {
			# Разбор строки в формате: Название: ID Вид Дата покупки:
			$LineMatch = [regex]::Match($Line, '^(.*):\s*(\d+)(?:[ \t]+([^\d\s][^\r\n]*?))?(?:[ \t]+(\d{1,2}\.\d{1,2}\.\d{4}))?\s*$')
			
			# Разбор строк с произвольным текстом после ID:
			if (!$LineMatch.Success) {
				$LineMatch = [regex]::Match($Line, '^(.*?):\s*(\d+)')
			}
			
			if ($LineMatch.Success) {
				$Result.Add([PSCustomObject]@{
					Name = $LineMatch.Groups[1].Value.Trim()
					ID = $LineMatch.Groups[2].Value.Trim()
					Kind = $LineMatch.Groups[3].Value.Trim()
					PurchaseDate = $LineMatch.Groups[4].Value
				})
			}
		}
	} catch { }
	
	return $Result
}

# Функция удаления дублей приложений по ID с сохранением исходного порядка:
function Remove-Duplicate-IDs {
	param ([array]$Items)
	
	$SeenIDs = @{}
	$Result = New-Object System.Collections.Generic.List[object]
	
	foreach ($Item in $Items) {
		$Key = "$($Item.ID)"
		if (-not $SeenIDs.ContainsKey($Key)) {
			$SeenIDs[$Key] = $true
			$Result.Add($Item)
		}
	}
	
	return $Result
}

# Функция получения списка из Files/AppsListCustom.txt:
function Get-Custom-List {
	Initialize-Custom-List-File
	
	# Возврат списка из кэша, если файл не изменился:
	$FileStamp = Get-FileStamp -FilePath $AppsListCustomPath
	if ($null -ne $FileStamp -and $FileStamp -eq $script:CustomListStamp) {
		return $script:CustomListCache
	}
	
	# Игнорирование вида приложения и даты покупки в пользовательском списке приложений:
	$List = @(Read-AppsListFile -FilePath $AppsListCustomPath | ForEach-Object {
		[PSCustomObject]@{
			Name = $_.Name
			ID = $_.ID
		}
	})
	
	# Удаление дублей приложений по ID внутри списка из Files/AppsListCustom.txt:
	$script:CustomListCache = @(Remove-Duplicate-IDs -Items $List)
	$script:CustomListStamp = $FileStamp
	
	return $script:CustomListCache
}

# Функция чтения сохраненных ID версий по версиям iOS из пользовательского списка приложений:
function Read-CustomIOSVersionMap {
	$ValuesByID = @{}
	
	if (!(Test-Path -LiteralPath $AppsListCustomPath -PathType Leaf)) {
		return [PSCustomObject]@{ VersionsByID = @{}; IOSVersions = @() }
	}
	
	# Возврат результата из кэша, если файл не изменился:
	$FileStamp = Get-FileStamp -FilePath $AppsListCustomPath
	if ($null -ne $FileStamp -and $FileStamp -eq $script:CustomIOSMapStamp) {
		return $script:CustomIOSMapCache
	}
	
	try {
		foreach ($Line in @(Get-Content -LiteralPath $AppsListCustomPath -Encoding UTF8 -ErrorAction Stop)) {
			if ([string]::IsNullOrWhiteSpace($Line) -or $Line.TrimStart().StartsWith('#')) { continue }
			
			# Разбор строки в формате: Название: ID | 15-16=ID версии:
			$Row = [regex]::Match($Line, '^\s*(.+?):\s*(\d{6,})\s*(?:\|\s*(.*))?\s*$')
			if (!$Row.Success) { continue }
			
			$AppID = $Row.Groups[2].Value
			foreach ($Field in @($Row.Groups[3].Value -split '\s*\|\s*')) {
				# Разбор поля с ID версии или NO_SUPPORT для версии iOS или диапазона версий iOS:
				$Match = [regex]::Match($Field, '^\s*(\d{1,2})(?:\s*-\s*(\d{1,2}))?\s*=\s*(\d+|NO_SUPPORT)\s*$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
				
				# Пропуск полей другого формата, например UNKNOWN и RETRY:
				if (!$Match.Success) { continue }
				
				$First = [int]$Match.Groups[1].Value
				$Last = if ($Match.Groups[2].Success) { [int]$Match.Groups[2].Value } else { $First }
				if ($First -lt 1 -or $Last -lt $First -or $Last -gt 99) { continue }
				
				# Накопление значений для каждой версии iOS:
				if (!$ValuesByID.ContainsKey($AppID)) { $ValuesByID[$AppID] = @{} }
				foreach ($IOS in $First..$Last) {
					if (!$ValuesByID[$AppID].ContainsKey($IOS)) {
						$ValuesByID[$AppID][$IOS] = New-Object 'System.Collections.Generic.HashSet[string]'
					}
					$null = $ValuesByID[$AppID][$IOS].Add($Match.Groups[3].Value.ToUpperInvariant())
				}
			}
		}
	} catch {
		Show-Error 'ErrorAppsListLoad'
		return [PSCustomObject]@{ VersionsByID = @{}; IOSVersions = @() }
	}
	
	# Отбор версий iOS с единственным числовым ID версии:
	$VersionsByID = @{}
	$IOSSet = New-Object 'System.Collections.Generic.HashSet[int]'
	foreach ($AppID in $ValuesByID.Keys) {
		foreach ($IOS in $ValuesByID[$AppID].Keys) {
			$Values = @($ValuesByID[$AppID][$IOS])
			if ($Values.Count -ne 1 -or $Values[0] -notmatch '^\d+$') { continue }
			
			if (!$VersionsByID.ContainsKey($AppID)) { $VersionsByID[$AppID] = @{} }
			$VersionsByID[$AppID][$IOS] = $Values[0]
			$null = $IOSSet.Add($IOS)
		}
	}
	
	# Сохранение результата в кэше:
	$script:CustomIOSMapCache = [PSCustomObject]@{
		VersionsByID = $VersionsByID
		IOSVersions = @($IOSSet | Sort-Object)
	}
	$script:CustomIOSMapStamp = $FileStamp
	
	return $script:CustomIOSMapCache
}

# Функция выбора версии iOS из сохраненных в пользовательском списке приложений:
function Read-CustomIOSVersion {
	param ([int[]]$IOSVersions)
	
	# Формирование пунктов меню по версиям iOS:
	$SortedIOS = @($IOSVersions | Sort-Object -Unique)
	$MenuItems = @(
		for ($i = 0; $i -lt $SortedIOS.Count; $i++) {
			"$($i + 1). $((Get-Lang 'CustomIOSMenuItem') -f $SortedIOS[$i])"
		}
	)
	$MenuText = (@("$(Get-Lang 'CustomIOSMenuTitle') $(Get-Lang 'CancelStep')") + $MenuItems) -join "`n"
	
	$Choice = Read-MenuChoice -MenuText "$MenuText`n" -OptionsCount $MenuItems.Count -AllowCancel
	if ($Choice -eq '0') { return $null }
	
	return $SortedIOS[[int]$Choice - 1]
}

# Функция получения пути к файлу Files/AppsListAccount.txt:
function Get-Account-List-Path {
	$SafeAccountName = $script:CurrentAppleAccount -replace '[\\/:*?"<>|]', '_'
	return Join-Path -Path $FilesFolderPath -ChildPath "AppsListAccount_${SafeAccountName}.txt"
}

# Функция нормализации названия приложения из истории покупок аккаунта Apple:
function ConvertTo-Account-AppName {
	param ([string]$Name)
	
	$RtlPattern = '[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFE]'
	
	$CleanName = [string]$Name
	$CleanName = $CleanName -replace '[\r\n]+', ' '
	$CleanName = $script:reHidden.Replace($CleanName, '')
	
	# Удаление текста справа налево, пустых скобок и разделителей вокруг него:
	if ($CleanName -match $RtlPattern) {
		$CleanName = $CleanName -replace $RtlPattern, ''
		$CleanName = $CleanName -replace '\(\s*\)|\[\s*\]|\{\s*\}|«\s*»|"\s*"', ''
		$CleanName = $CleanName -replace '^[\s|¦‖\-–—:]+|[\s|¦‖\-–—:]+$', ''
	}
	
	$CleanName = $CleanName -replace '^\s*[|¦‖]+\s*|\s*[|¦‖]+\s*$', ''
	$CleanName = $CleanName -replace '\s{2,}', ' '
	$CleanName = $CleanName.Trim()
	
	# Название полностью из удаленных символов:
	if ([string]::IsNullOrWhiteSpace($CleanName)) { return "Unknown" }
	
	return $CleanName
}

# Функция преобразования формата даты:
function Convert-DateText {
	param ([string]$DateText)
	
	# Формат даты ISO 8601:
	if ($DateText -match '^(\d{4})-(\d{2})-(\d{2})') {
		return ("{0}.{1}.{2}" -f $Matches[3], $Matches[2], $Matches[1])
	}
	
	$MonthNumbers = @{ Jan = 1; Feb = 2; Mar = 3; Apr = 4; May = 5; Jun = 6; Jul = 7; Aug = 8; Sep = 9; Oct = 10; Nov = 11; Dec = 12 }
	
	$DateDay = $null
	$DateMonthName = $null
	$DateYear = $null
	
	if ($DateText -match '([A-Za-z]{3})[A-Za-z]*\.?\s+(\d{1,2})\D+?(\d{4})') {
		# Формат даты в аккаунтах США:
		$DateMonthName = $Matches[1]
		$DateDay = [int]$Matches[2]
		$DateYear = $Matches[3]
	} elseif ($DateText -match '(\d{1,2})\D+?([A-Za-z]{3})[A-Za-z]*\D*?(\d{4})') {
		# Формат даты в других аккаунтах:
		$DateDay = [int]$Matches[1]
		$DateMonthName = $Matches[2]
		$DateYear = $Matches[3]
	}
	
	if ($null -ne $DateMonthName -and $MonthNumbers.ContainsKey($DateMonthName)) {
		return ("{0:D2}.{1:D2}.{2}" -f $DateDay, [int]$MonthNumbers[$DateMonthName], $DateYear)
	}
	
	return $DateText
}

# Функция получения числового ключа даты покупки:
function Get-PurchaseDateKey {
	param ([string]$DateText)
	
	if ($DateText -match '^(\d{1,2})\.(\d{1,2})\.(\d{4})$') {
		return (([int]$Matches[3] * 10000) + ([int]$Matches[2] * 100) + [int]$Matches[1])
	}
	
	return 0
}

# Функция запроса списка приложений из истории покупок аккаунта Apple:
function Get-Purchased-Apps {
	param ([string[]]$ListArgs)
	
	$CommandOutput = Invoke-ipatool list-purchases @ListArgs | Out-String
	$AppsMatch = [System.Text.RegularExpressions.Regex]::Match($CommandOutput, '(?m)\bapps=(\[.*\])')
	if (!$AppsMatch.Success) {
		return [PSCustomObject]@{ Success = $false; Output = $CommandOutput; Apps = @() }
	}
	
	try {
		$Apps = @($AppsMatch.Groups[1].Value | ConvertFrom-Json -ErrorAction Stop | ForEach-Object { $_ })
	} catch { return [PSCustomObject]@{ Success = $false; Output = ""; Apps = @() } }
	
	# Исключение видов покупок из списка исключений:
	$Apps = @(
		$Apps |
			Where-Object { ![string]::IsNullOrWhiteSpace([string]$_.id) -and ([string]$_.kind).Trim() -notin $script:AccountExcludedKinds }
	)
	
	# Порядок вывода списка приложений из истории покупок аккаунта Apple:
	[array]::Reverse($Apps)
	
	$Result = New-Object System.Collections.Generic.List[object]
	foreach ($App in $Apps) {
		$Result.Add([PSCustomObject]@{
			Name = ConvertTo-Account-AppName -Name ([string]$App.name)
			ID = [string]$App.id
			Kind = ([string]$App.kind).Trim()
			PurchaseDate = Convert-DateText -DateText ([string]$App.purchaseDate)
		})
	}
	
	return [PSCustomObject]@{ Success = $true; Output = $CommandOutput; Apps = $Result.ToArray() }
}

# Функция сортировки списка приложений из истории покупок аккаунта Apple по дате покупки:
function Sort-Apps-By-Date {
	param ([array]$Apps)
	
	if ($Apps.Count -eq 0) { return @() }
	
	$Keyed = New-Object System.Collections.Generic.List[object]
	for ($i = 0; $i -lt $Apps.Count; $i++) {
		$Keyed.Add([PSCustomObject]@{
			Key = (Get-PurchaseDateKey -DateText ([string]$Apps[$i].PurchaseDate))
			Index = $i
			App = $Apps[$i]
		})
	}
	
	return @($Keyed | Sort-Object -Property Key, Index | ForEach-Object { $_.App })
}

# Функция сохранения списка приложений из истории покупок аккаунта Apple в Files/AppsListAccount.txt:
function Save-Account-List {
	param (
		[string]$FilePath,
		[array]$Apps
	)
	
	if ($Apps.Count -eq 0) { return }
	
	$Lines = New-Object System.Collections.Generic.List[string]
	foreach ($App in $Apps) {
		$AppName = [string]$App.Name
		$LineParts = @($App.ID, $App.Kind, $App.PurchaseDate) | Where-Object { ![string]::IsNullOrWhiteSpace([string]$_) }
		$Lines.Add("${AppName}: $($LineParts -join ' ')")
	}
	
	# Запись во временный файл и замена основного файла после успешной записи:
	$TempPath = "${FilePath}.tmp"
	try {
		[System.IO.File]::WriteAllLines($TempPath, $Lines.ToArray(), (New-Object System.Text.UTF8Encoding($false)))
		Move-Item -LiteralPath $TempPath -Destination $FilePath -Force -ErrorAction Stop
	} catch {
		if (Test-Path -LiteralPath $TempPath) {
			Remove-Item -LiteralPath $TempPath -Force -ErrorAction SilentlyContinue
		}
	}
}

# Функция получения списка приложений из истории покупок аккаунта Apple с сохранением в Files/AppsListAccount.txt:
function Get-Account-Apps {
	$CachePath = Get-Account-List-Path
	$CachedApps = @(Read-AppsListFile -FilePath $CachePath)
	
	# Удаление из списка приложений из истории покупок аккаунта Apple иных видов покупок:
	$FilteredCachedApps = @($CachedApps | Where-Object { ([string]$_.Kind) -notin $script:AccountExcludedKinds })
	if ($FilteredCachedApps.Count -ne $CachedApps.Count) {
		$CachedApps = $FilteredCachedApps
		Save-Account-List -FilePath $CachePath -Apps $CachedApps
	}
	
	# Определение года и ID последней покупки в сохраненном списке приложений:
	$LastKey = 0
	$LastID = ""
	foreach ($CachedApp in $CachedApps) {
		$DateKey = Get-PurchaseDateKey -DateText ([string]$CachedApp.PurchaseDate)
		if ($DateKey -gt 0 -and $DateKey -ge $LastKey) {
			$LastKey = $DateKey
			$LastID = [string]$CachedApp.ID
		}
	}
	$LastYear = [int][Math]::Floor($LastKey / 10000)
	
	# Повторная загрузка списка приложений, начиная с года последней покупки:
	if ($LastYear -gt 0 -and $LastYear -le (Get-Date).Year) {
		Separator
		Write-Host ((Get-Lang "AccountAppsListUpdate") -f $LastYear)
		
		$UpdateResult = Get-Purchased-Apps -ListArgs @("--since-year", "$LastYear")
		
		# Проверка наличия последнего сохраненного приложения в ответе:
		if ($UpdateResult.Success -and (@($UpdateResult.Apps | Where-Object { $_.ID -eq $LastID }).Count -gt 0)) {
			$KnownIDs = @{}
			foreach ($CachedApp in $CachedApps) {
				$KnownIDs[[string]$CachedApp.ID] = $true
			}
			
			# Добавление отсутствующих приложений в список:
			$NewApps = @()
			foreach ($UpdateApp in $UpdateResult.Apps) {
				if (!$KnownIDs.ContainsKey($UpdateApp.ID)) {
					$KnownIDs[$UpdateApp.ID] = $true
					$NewApps += $UpdateApp
				}
			}
			
			if ($NewApps.Count -eq 0) {
				return [PSCustomObject]@{ Success = $true; Apps = $CachedApps }
			}
			
			$MergedApps = @(Sort-Apps-By-Date -Apps (@($CachedApps) + $NewApps))
			Save-Account-List -FilePath $CachePath -Apps $MergedApps
			return [PSCustomObject]@{ Success = $true; Apps = $MergedApps }
		}
	}
	
	# Загрузка полного списка приложений из истории покупок аккаунта Apple при первой загрузке и ошибке повторной загрузки:
	Separator
	Write-Host (Get-Lang "AccountAppsListLoad")
	$FullResult = Get-Purchased-Apps -ListArgs @("--all")
	
	if ($FullResult.Success) {
		$FullApps = @(Sort-Apps-By-Date -Apps @(Remove-Duplicate-IDs -Items $FullResult.Apps))
		Save-Account-List -FilePath $CachePath -Apps $FullApps
		return [PSCustomObject]@{ Success = $true; Apps = $FullApps }
	}
	
	if (![string]::IsNullOrWhiteSpace($FullResult.Output)) {
		Write-Host $FullResult.Output.Trim()
	}
	
	# Вывод ранее сохраненного списка приложений при ошибке загрузки полного списка приложений:
	if ($CachedApps.Count -gt 0) {
		Show-Error "ErrorAppsListAccountUpdate"
		return [PSCustomObject]@{ Success = $true; Apps = $CachedApps }
	}
	
	Show-Error "ErrorAppsListAccountLoad"
	return [PSCustomObject]@{ Success = $false; Apps = @() }
}

# Функция получения результата параллельного запроса:
function Get-StartupResponse {
	param ($Task)
	
	if ($null -eq $Task) { return $null }
	
	try {
		# Ожидание завершения запроса:
		if ($Task.Wait(6000)) { return ,$Task.Result }
	} catch {
		# Вывод причины ошибки в режиме разработчика:
		if ($script:IsDebugEnabled) {
			Write-Host $_.Exception.GetBaseException().Message -ForegroundColor DarkGray
		}
	}
	
	return $null
}

# Функция предварительной загрузки файлов Files/AppsList.txt и Files/Warning.txt:
function Initialize-RemoteFiles {
	$RemoteFiles = @(
		[PSCustomObject]@{
			Task = $script:StartupRequests.AppsList
			Temp = $AppsListTempPath
			Final = $AppsListPath
			AllowEmpty = $false
		}
		[PSCustomObject]@{
			Task = $script:StartupRequests.Warning
			Temp = $WarningTempPath
			Final = $WarningPath
			AllowEmpty = $true
		}
	)
	
	foreach ($RemoteFile in $RemoteFiles) {
		try {
			# Результат параллельной загрузки:
			$FileBytes = Get-StartupResponse -Task $RemoteFile.Task
			if ($null -eq $FileBytes -or ($FileBytes.Length -eq 0 -and -not $RemoteFile.AllowEmpty)) {
				throw "Download failed"
			}
			
			# Запись во временный файл:
			[System.IO.File]::WriteAllBytes($RemoteFile.Temp, $FileBytes)
			
			# Проверка наличия временного файла:
			if (Test-Path -LiteralPath $RemoteFile.Temp) {
				# Замена файла после успешной загрузки:
				Move-Item -LiteralPath $RemoteFile.Temp -Destination $RemoteFile.Final -Force -ErrorAction Stop
			}
		} catch {
			# Получение имени файла и вывод ошибки загрузки в консоль:
			$FileName = Split-Path -Leaf $RemoteFile.Final
			Separator
			Write-Host "$(Get-Lang "ErrorDownloadFiles") $FileName" -ForegroundColor DarkRed
			
			# Удаление временного файла:
			if (Test-Path -LiteralPath $RemoteFile.Temp) {
				Remove-Item -LiteralPath $RemoteFile.Temp -Force -ErrorAction SilentlyContinue
			}
		}
	}
	
	# Освобождение ресурсов параллельных запросов:
	if ($null -ne $script:StartupRequests -and $null -ne $script:StartupRequests.Client) {
		$script:StartupRequests.Client.Dispose()
		$script:StartupRequests.Client = $null
	}
	
	# Чтение предупреждения из Files/Warning.txt и сохранение в памяти:
	$script:WarningText = $null
	
	if (Test-Path -LiteralPath $WarningPath) {
		$script:WarningText = Get-Content -LiteralPath $WarningPath -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
	}
}

# Функция чтения данных из Files/PurchasedAppsList.json:
function Read-PurchasedAppsData {
	# Возврат пустых данных при отсутствии файла или его содержимого:
	if (!(Test-Path -LiteralPath $PurchasedAppsListFilePath)) { return [PSCustomObject]@{} }
	
	$JsonRaw = Get-Content -LiteralPath $PurchasedAppsListFilePath -Raw -Encoding UTF8 -ErrorAction Stop
	if ([string]::IsNullOrWhiteSpace($JsonRaw)) { return [PSCustomObject]@{} }
	
	$Data = $JsonRaw | ConvertFrom-Json -ErrorAction Stop
	if ($null -eq $Data) { return [PSCustomObject]@{} }
	
	return $Data
}

# Функция получения ID приложений, приобретенных скриптом на текущем аккаунте:
function Get-PurchasedAppIDs {
	$PurchasedIDs = @{}
	
	try {
		$Data = Read-PurchasedAppsData
		if ($Data.psobject.Properties.Name -contains $script:CurrentAppleAccount) {
			foreach ($Record in @($Data."$script:CurrentAppleAccount")) {
				$RecordID = [string]$Record.AppID
				if (![string]::IsNullOrWhiteSpace($RecordID)) {
					$PurchasedIDs[$RecordID] = $true
				}
			}
		}
	} catch { $PurchasedIDs = @{} }
	
	return $PurchasedIDs
}

# Функция сохранения списка приложений, приобретенных скриптом, в Files/PurchasedAppsList.json:
function Save-Purchased-App {
	param (
		[string]$AppID,
		[string]$AppNameOnly
	)
	
	if ([string]::IsNullOrWhiteSpace($AppNameOnly) -or $AppNameOnly -eq "Unknown") { return }
	
	# Пропуск сохранения при поврежденном файле:
	try {
		$Data = Read-PurchasedAppsData
	} catch { return }
	
	# Получение списка приложений для текущего аккаунта:
	$AccountApps = @()
	if ($Data.psobject.Properties.Name -contains $script:CurrentAppleAccount) {
		$AccountApps = @($Data."$script:CurrentAppleAccount" | Where-Object { $null -ne $_ })
	} else {
		$Data | Add-Member -MemberType NoteProperty -Name $script:CurrentAppleAccount -Value @()
	}
	
	# Загрузка списка из Files/AppsList.txt:
	Initialize-Repo-List
	
	# Создание хэш-таблицы для поиска актуальных имен и индексов:
	$ReferenceMap = @{}
	for ($i = 0; $i -lt $script:RepoParsedList.Count; $i++) {
		$RefApp = $script:RepoParsedList[$i]
		$ReferenceMap[$RefApp.ID] = @{ Index = $i; Name = $RefApp.Name }
	}
	
	# Добавление приложений из Files/AppsListCustom.txt:
	$CustomList = @(Get-Custom-List)
	for ($i = 0; $i -lt $CustomList.Count; $i++) {
		$RefApp = $CustomList[$i]
		if ($ReferenceMap.ContainsKey($RefApp.ID)) {
			$ReferenceMap[$RefApp.ID].Name = $RefApp.Name
		} else {
			$ReferenceMap[$RefApp.ID] = @{ Index = $script:RepoParsedList.Count + $i; Name = $RefApp.Name }
		}
	}
	
	$IsDuplicate = $false
	
	# Синхронизация имен сохраненных приложений со списком и поиск дубликатов:
	foreach ($Item in $AccountApps) {
		if ($ReferenceMap.ContainsKey($Item.AppID)) {
			$Item.Name = $ReferenceMap[$Item.AppID].Name
		}
		if ($Item.AppID -eq $AppID) {
			$IsDuplicate = $true
		}
	}
	
	# Добавление нового приложения:
	if (-not $IsDuplicate) {
		$NewItem = [PSCustomObject]@{
			Name = $AppNameOnly;
			AppID = $AppID }
		$AccountApps = @($AccountApps) + $NewItem
	}
	
	# Сортировка:
	$AccountApps = @($AccountApps | Sort-Object `
		@{ Expression = { if ($ReferenceMap.ContainsKey($_.AppID)) { $ReferenceMap[$_.AppID].Index } else { [int]::MaxValue } } }, `
		@{ Expression = {
			$Name = [regex]::Replace("$($_.Name)".ToUpper().Replace('Ё','Е'), '\d+', { $args[0].Value.PadLeft(10, '0') })
			[BitConverter]::ToString([Text.Encoding]::BigEndianUnicode.GetBytes($Name))
		} })
	
	# Сохранение данных:
	$Data."$script:CurrentAppleAccount" = $AccountApps
	$Data | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $PurchasedAppsListFilePath -Encoding UTF8
}

# Функция вывода предупреждения из Files/Warning.txt:
function Show-WarningMsg {
	if (![string]::IsNullOrWhiteSpace($script:WarningText)) {
		Separator
		Write-Host $script:WarningText -BackgroundColor Yellow -ForegroundColor Black
	}
}

# Функция поиска имени приложения по кэшу:
function Get-Repo-AppName {
	param ([string]$AppID)
	Initialize-Repo-List
	# Поиск в Files/AppsListCustom.txt:
	foreach ($CustomApp in @(Get-Custom-List)) {
		if ($CustomApp.ID -eq $AppID) { return $CustomApp.Name }
	}
	
	# Поиск в Files/AppsList.txt:
	if ($script:RepoNames.ContainsKey($AppID)) { return $script:RepoNames[$AppID] }
	
	return $null
}

# Функция перемещения и автоматического переименования:
function Move-IPA-Files {
	param (
		[string]$AppID,
		[string]$AppName
	)
	# Создание папки Apps:
	if (!(Test-Path -LiteralPath $AppsFolderPath)) {
		New-Item -Path $AppsFolderPath -ItemType Directory -Force | Out-Null
	}
	
	$ipaFiles = Get-ChildItem -LiteralPath $PSScriptRoot -Filter "*.ipa" -File
	if ($ipaFiles) {
		foreach ($File in $ipaFiles) {
			$DestPath = Join-Path -Path $AppsFolderPath -ChildPath $File.Name
			Move-Item -LiteralPath $File.FullName -Destination $DestPath -Force
			Write-Host (Get-Lang "FileSaved")
			
			$Meta = Get-IPA-Metadata -ipaPath $DestPath
			if ($Meta) {
				# Название и версия приложения из имени файла ipatool:
				$FileBaseName = $File.BaseName -replace '[\\/:*?"<>|]', ''
				if ($FileBaseName -match '^(.+?)\s+(\S+)$') {
					$FinalAppName = $Matches[1]
					$AppVersion = $Matches[2]
				} else {
					$FinalAppName = $FileBaseName
					$AppVersion = "0"
				}
				
				# Проверка Files/AppsList.txt:
				if ([string]::IsNullOrWhiteSpace($AppName) -or $AppName -eq "Unknown") {
					$RepoName = Get-Repo-AppName -AppID $AppID
					if (![string]::IsNullOrWhiteSpace($RepoName)) {
						$AppName = $RepoName
					}
				}
				
				# Применение найденного имени:
				if (![string]::IsNullOrWhiteSpace($AppName) -and $AppName -ne "Unknown") {
					$FinalAppName = $AppName -replace '[\\/:*?"<>|]', ''
				}
				
				# Удаление пробелов вокруг дефиса в названии приложения:
				$FinalAppName = $FinalAppName -replace '\s*-\s*', '-'
				
				# Части имени файла с учетом настроек:
				$NameParts = @($FinalAppName)
				if ($script:FinalAppNameID) {
					$ItemID = Get-IPA-ItemID -ipaPath $DestPath
					if (![string]::IsNullOrWhiteSpace($ItemID)) { $NameParts += "id$ItemID" }
				}
				$NameParts += $AppVersion
				if ($script:FinalAppNameMinIOS) {
					$NameParts += $Meta.Platform
					$NameParts += "$($Meta.MinIOS)+"
				}
				if ($script:FinalAppNameAccount) { $NameParts += $script:CurrentAppleAccount }
				
				# Формирование имени файла и замена всех пробелов на "_":
				$NewName = "$($NameParts -join '_').ipa" -replace '\s+', '_'
				$TargetFile = Join-Path -Path $AppsFolderPath -ChildPath $NewName
				
				if (Test-Path -LiteralPath $TargetFile) {
					Remove-Item -LiteralPath $TargetFile -Force -ErrorAction SilentlyContinue
				}
				
				Rename-Item -LiteralPath $DestPath -NewName $NewName -Force
				Write-Host "$(Get-Lang 'FileName') $NewName"
				Write-Host "$((Get-Lang 'MinPlatformVersion') -f $Meta.Platform) $($Meta.MinIOS)"
				
			}
		}
	}
}

# Функция проверки числового ввода:
function Test-NumericInput {
	param ([string]$InputValue)
	if ([string]::IsNullOrWhiteSpace($InputValue) -or $InputValue -notmatch '^\d+$') {
		Show-Error "ErrorInvalidInput"
		return $false
	}
	return $true
}

# Функция разделения введенных номеров на части:
function Split-SelectionParts {
	param ([string]$Selection)
	
	# Удаление пробелов вокруг дефиса и разделение по запятым и пробелам:
	$Normalized = $Selection -replace '\s*-\s*', '-'
	
	return @($Normalized -split '[,\s]+' | Where-Object { $_ -ne '' })
}

# Функция формирования подсказки диапазона номеров:
function Get-SelectionRange {
	param ([int]$MaxCount)
	
	if ($MaxCount -le 1) { return "1" }
	
	return "1-$MaxCount"
}

# Функция получения введенных номеров и диапазонов:
function Parse-NumberSelection {
	param (
		[string]$Selection,
		[int]$MaxCount
	)
	$SelectedIndices = @()
	$Parts = @(Split-SelectionParts -Selection $Selection)
	
	foreach ($Part in $Parts) {
		if ($Part -match '^[1-9][0-9]*-[1-9][0-9]*$') {
			$Range = $Part -split '-'
			$Start = 0; $End = 0
			if (![int]::TryParse($Range[0], [ref]$Start) -or ![int]::TryParse($Range[1], [ref]$End)) { return $null }
			$RangeStart = [Math]::Min($Start, $End)
			$RangeEnd = [Math]::Min([Math]::Max($Start, $End), $MaxCount)
			if ($RangeStart -le $RangeEnd) { $SelectedIndices += $RangeStart..$RangeEnd }
		} elseif ($Part -match '^[1-9][0-9]*$') {
			$Val = 0
			if (![int]::TryParse($Part, [ref]$Val)) { return $null }
			$SelectedIndices += $Val
		} else { return $null }
	}
	
	$SelectedIndices = $SelectedIndices | Select-Object -Unique | Where-Object { $_ -le $MaxCount }
	
	if ($SelectedIndices.Count -eq 0) { return $null }
	return $SelectedIndices
}

# Функция запроса номеров:
function Read-NumberSelection {
	param (
		[string]$PromptKey,
		[int]$MaxCount,
		[string]$HintKey,
		[string[]]$Items = @()
	)
	
	while ($true) {
		# Вывод подсказки о вводе нескольких номеров:
		if (![string]::IsNullOrEmpty($HintKey) -and $MaxCount -gt 1) {
			Write-Host (Get-Lang $HintKey)
			Separator
		}
		
		# Формирование запроса со списком пунктов или с диапазоном номеров:
		if ($Items.Count -gt 0) {
			$SelectionPrompt = Format-MenuText -Title "$(Get-Lang $PromptKey) $(Get-Lang 'CancelStep')" -Items $Items
		} else {
			$SelectionPrompt = "$(Get-Lang $PromptKey) ($(Get-SelectionRange -MaxCount $MaxCount)) $(Get-Lang 'CancelStep')`n"
		}
		$Selection = Read-InputLine -Prompt $SelectionPrompt
		
		# Отмена выбора при закрытом потоке ввода:
		if ($null -eq $Selection) { return $null }
		
		if ($Selection -eq '0') { return $null }
		
		if ([string]::IsNullOrWhiteSpace($Selection)) {
			Show-Error "ErrorInvalidInput"
			Separator
			continue
		}
		
		$SelectedIndices = Parse-NumberSelection -Selection $Selection -MaxCount $MaxCount
		if ($null -eq $SelectedIndices) {
			Show-Error "ErrorInvalidInput"
			Separator
			continue
		}
		
		return $SelectedIndices
	}
}

# Функция запроса порядковых номеров из таблицы ID версий или ID версий:
function Read-VersionIDSelection {
	param ([array]$VersionMapping)
	
	$MaxCount = @($VersionMapping).Count
	
	while ($true) {
		# Вывод подсказки о пакетном вводе номеров:
		if ($MaxCount -gt 1) {
			Write-Host (Get-Lang "BatchHintVersionIDs")
			Separator
		}
		
		$SelectionPrompt = "$(Get-Lang 'AskVersionsListNum') ($(Get-SelectionRange -MaxCount $MaxCount)) $(Get-Lang 'CancelStep')`n"
		$Selection = Read-InputLine -Prompt $SelectionPrompt
		
		# Отмена выбора при закрытом потоке ввода:
		if ($null -eq $Selection) { return $null }
		
		if ($Selection -eq '0') { return $null }
		
		if ([string]::IsNullOrWhiteSpace($Selection)) {
			Show-Error "ErrorInvalidInput"
			Separator
			continue
		}
		
		# Разделение введенных значений на ID версий и порядковые номера:
		$CustomIDs = @()
		$IndexParts = @()
		foreach ($Part in @(Split-SelectionParts -Selection $Selection)) {
			if ($Part -match '^\d{6,}$') {
				$CustomIDs += $Part
			} else {
				$IndexParts += $Part
			}
		}
		
		# Преобразование порядковых номеров в ID версий из таблицы:
		$SelectedIDs = @()
		if ($IndexParts.Count -gt 0) {
			$SelectedIndices = Parse-NumberSelection -Selection ($IndexParts -join ',') -MaxCount $MaxCount
			if ($null -eq $SelectedIndices) {
				Show-Error "ErrorInvalidInput"
				Separator
				continue
			}
			
			foreach ($Index in $SelectedIndices) {
				$SelectedIDs += [string]$VersionMapping[$Index - 1].ID
			}
		}
		
		# Добавление ID версий и удаление дублей:
		$SelectedIDs = @(($SelectedIDs + $CustomIDs) | Select-Object -Unique)
		
		if ($SelectedIDs.Count -eq 0) {
			Show-Error "ErrorInvalidInput"
			Separator
			continue
		}
		
		return $SelectedIDs
	}
}

# Функция получения вида ID для приложения:
function Get-AppReference {
	param (
		[string]$AppID,
		[string]$BundleID
	)
	
	# Приоритет использования ID:
	if (![string]::IsNullOrWhiteSpace($AppID)) {
		if (Test-NumericInput -InputValue $AppID) { return @("-i", $AppID) }
		
		return @()
	}
	
	if ($BundleID -match '^[A-Za-z0-9._-]+$') { return @("-b", $BundleID) }
	
	return @()
}

# Функция загрузки приложений:
function IPA-Download {
	param (
		[string]$AppID,
		[string]$AppName,
		[string]$BundleID,
		[string]$ExternalVersionID
	)
	
	$AppRef = @(Get-AppReference -AppID $AppID -BundleID $BundleID)
	if ($AppRef.Count -eq 0) { return }
	
	if (![string]::IsNullOrWhiteSpace($ExternalVersionID)) {
		# Загрузка сборки по ID версии из пользовательского списка:
		Invoke-ipatool download @AppRef --external-version-id $ExternalVersionID
	} else {
		Invoke-ipatool download @AppRef --purchase
	}
	Move-IPA-Files -AppID $AppID -AppName $AppName
}

# Функция выбора версий приложения для загрузки:
function IPA-Select-Versions {
	param (
		[string]$AppID,
		[string]$BundleID
	)
	
	$AppRef = @(Get-AppReference -AppID $AppID -BundleID $BundleID)
	if ($AppRef.Count -eq 0) { return }
	
	Separator
	Write-Host (Get-Lang "LoadingVersionsIDList")
	
	$RawOutput = Invoke-ipatool list-versions @AppRef --purchase
	
	if ($RawOutput -match "Error:") {
		Write-Host $RawOutput -ForegroundColor DarkRed
		return
	}
	
	# Проверка на пустой ответ:
	if ([string]::IsNullOrEmpty($RawOutput)) {
		Show-Error "ErrorNoVersionsFound"
		return
	}
	
	# Извлечение всех версий:
	$RawVersions = [regex]::Matches($RawOutput, '(?<=")\d+(?=")') | ForEach-Object { $_.Value }
	
	# Вывод ошибки, если версии приложения не найдены:
	if ($RawVersions.Count -eq 0) {
		Show-Error "ErrorNoVersionsFound"
		return
	}
	
	$VersionList = New-Object System.Collections.Generic.List[object]
	$Counter = 1
	foreach ($VersionID in $RawVersions) {
		$VersionList.Add([PSCustomObject]@{
			Num = $Counter
			ID = $VersionID
		})
		$Counter++
	}
	$VersionMapping = $VersionList.ToArray()
	
	Separator
	Out-Table -Data @($VersionMapping) -Headers (Get-Lang "HeaderNum"), (Get-Lang "HeaderVersionID") -Properties "Num", "ID"
	Separator
	
	# Запрос порядковых номеров или ID версий для вычисления и вывода версий:
	$PreSelectedIDs = Read-VersionIDSelection -VersionMapping $VersionMapping
	
	# Ввод 0: возврат в главное меню:
	if ($null -eq $PreSelectedIDs) {
		$script:BatchCancelled = $true
		return
	}
	
	$DetailedMapping = @()
	$DetailCounter = 1
	
	Separator
	Write-Host (Get-Lang "VersionsListLoad")
	
	# Запрос метаданных для выбранных ID пулом процессов:
	$MetadataArguments = New-Object System.Collections.Generic.List[object]
	foreach ($VersionID in $PreSelectedIDs) {
		$MetadataArguments.Add(@("get-version-metadata") + $AppRef + @("--external-version-id", [string]$VersionID))
	}
	$MetadataResults = @(Invoke-ipatoolParallel -ArgumentSets $MetadataArguments.ToArray())
	
	foreach ($VersionID in $PreSelectedIDs) {
		$MetadataResult = $MetadataResults[$DetailCounter - 1]
		$MetaText = $MetadataResult.Output
		
		# Повторный последовательный запрос при ошибке параллельного запуска:
		if ($MetadataResult.ExitCode -ne 0 -and $MetaText -notmatch 'displayVersion=') {
			$MetaText = (Invoke-ipatool get-version-metadata @AppRef --external-version-id $VersionID | Out-String)
		}
		
		$DisplayVersion = if ($MetaText -match 'displayVersion=([^\s,]+)') { $Matches[1] } else { "NA" }
		$DisplayVersion = $script:reANSI.Replace($DisplayVersion, '')
		
		# Дата выхода версии из значения releaseDate:
		$ReleaseDate = if ($MetaText -match 'releaseDate=([^\s,]+)') { $Matches[1] } else { "NA" }
		$ReleaseDate = Convert-DateText -DateText ($script:reANSI.Replace($ReleaseDate, ''))
		
		# Минимальная версия iOS из значения minimumOSVersion:
		$MinOSVersion = if ($MetaText -match 'minimumOSVersion=([^\s,]+)') { $Matches[1] } else { "NA" }
		$MinOSVersion = $script:reANSI.Replace($MinOSVersion, '')
		
		$DetailedMapping += [PSCustomObject]@{
			Index = $DetailCounter
			ID = $VersionID
			Version = $DisplayVersion
			ReleaseDate = $ReleaseDate
			MinOS = $MinOSVersion
		}
		$DetailCounter++
	}
	
	Separator
	Write-Host (Get-Lang "SelectedVersionsList")
	Separator
	
	# Отрисовка таблицы:
	Out-Table -Data $DetailedMapping -Headers (Get-Lang "HeaderNum"), (Get-Lang "HeaderVersion"), (Get-Lang "HeaderReleaseDate"), (Get-Lang "HeaderMinIOS"), (Get-Lang "HeaderVersionID") -Properties "Index", "Version", "ReleaseDate", "MinOS", "ID"
	Separator
	
	# Запрос порядковых номеров версий для загрузки:
	$FinalIndices = Read-NumberSelection -PromptKey 'AskVersionsDownloadNum' -MaxCount $DetailedMapping.Count -HintKey 'BatchHintVersions'
	
	# Ввод 0: возврат в главное меню:
	if ($null -eq $FinalIndices) {
		$script:BatchCancelled = $true
		return
	}
	
	# Сохранение выбранных версий приложения:
	$script:VersionSelections["$AppID|$BundleID"] = [PSCustomObject]@{
		Account = $script:CurrentAppleAccount
		Versions = @($FinalIndices | ForEach-Object { $DetailedMapping[$_ - 1] })
	}
}

# Функция загрузки выбранных версий приложения:
function IPA-Download-With-Version {
	param (
		[string]$AppID,
		[string]$AppName,
		[string]$BundleID
	)
	
	# Пропуск приложения без выбранных версий:
	$Selection = $script:VersionSelections["$AppID|$BundleID"]
	if ($null -eq $Selection) { return }
	
	$AppRef = @(Get-AppReference -AppID $AppID -BundleID $BundleID)
	if ($AppRef.Count -eq 0) { return }
	
	# Получение лицензии на аккаунте, отличном от аккаунта выбора версий:
	if ($Selection.Account -ne $script:CurrentAppleAccount) {
		$RawOutput = Invoke-ipatool list-versions @AppRef --purchase
		if ($RawOutput -match "Error:") {
			Write-Host $RawOutput -ForegroundColor DarkRed
			return
		}
	}
	
	# Загрузка выбранных финальных версий:
	$VersionsTotal = @($Selection.Versions).Count
	$VersionsCurrent = 0
	foreach ($SelectedToDownload in @($Selection.Versions)) {
		$VersionsCurrent++
		Separator
		
		# Вывод выбранной версии приложения:
		Write-Host "$VersionsCurrent/$VersionsTotal $(Get-Lang 'SelectedVersion') $($SelectedToDownload.Version)"
		$FinalID = $SelectedToDownload.ID
		Invoke-ipatool download @AppRef --external-version-id $FinalID
		Move-IPA-Files -AppID $AppID -AppName $AppName
	}
}

# Функция выполнения действия с приложением:
function Invoke-AppAction {
	param (
		[string]$AppID,
		[string]$BundleID,
		[string]$AppName,
		[string]$DisplayName,
		[string]$ExternalVersionID,
		[ValidateSet("Purchase", "Download", "SelectVersions", "DownloadVersion")][string]$Action,
		[int]$Current,
		[int]$Total
	)
	Separator
	
	# ID приложения:
	$AppIdentifier = if (![string]::IsNullOrWhiteSpace($AppID)) { "ID: $AppID" } else { "$(Get-Lang 'HeaderBundleID') $BundleID" }
	Write-Host "$Current/$Total $(Get-Lang 'SelectedApp') $DisplayName ($AppIdentifier)"
	switch ($Action) {
		"Purchase" {
			Invoke-ipatool purchase -i $AppID
			Save-Purchased-App -AppID $AppID -AppNameOnly $AppName
		}
		"Download" {
			IPA-Download -AppID $AppID -AppName $AppName -BundleID $BundleID -ExternalVersionID $ExternalVersionID
		}
		"SelectVersions" {
			IPA-Select-Versions -AppID $AppID -BundleID $BundleID
		}
		"DownloadVersion" {
			IPA-Download-With-Version -AppID $AppID -AppName $AppName -BundleID $BundleID
		}
	}
}

# Функция выполнения действия со списком выбранных приложений:
function Invoke-AppsBatch {
	param (
		$Apps,
		[ValidateSet("Purchase", "Download", "SelectVersions", "DownloadVersion")][string]$Action
	)
	
	if ($null -eq $Apps) { return }
	
	$AppsTotal = @($Apps).Count
	$AppsCurrent = 0
	foreach ($App in @($Apps)) {
		$AppsCurrent++
		Invoke-AppAction -AppID $App.ID -BundleID $App.BundleID -AppName $App.Name -DisplayName $App.Display -ExternalVersionID $App.ExternalVersionID -Action $Action -Current $AppsCurrent -Total $AppsTotal
		
		# Прерывание обработки остальных приложений при вводе 0:
		if ($script:BatchCancelled) { break }
	}
}

# Функция вывода данных текущего аккаунта Apple:
function Show-AuthData {
	Separator
	Write-Host (Get-Lang "AuthData")
	Invoke-ipatool auth info
}

# Функция массовой покупки или загрузки выбранных приложений:
function Invoke-AccountsBatch {
	param (
		$Apps,
		[ValidateSet("Purchase", "Download", "DownloadVersion")][string]$Action
	)
	
	if ($null -eq $Apps) { return }
	
	# Сброс признака прерывания пакетной обработки:
	$script:BatchCancelled = $false
	
	# Выбор версий приложений на текущем аккаунте:
	if ($Action -eq "DownloadVersion") {
		$script:VersionSelections = @{}
		Invoke-AppsBatch -Apps $Apps -Action "SelectVersions"
		
		# Возврат в главное меню при вводе 0 или отсутствии выбранных версий:
		if ($script:BatchCancelled -or $script:VersionSelections.Count -eq 0) { return }
	}
	
	# Исходный аккаунт и список аккаунтов для выполнения действия:
	$OriginalAccount = $script:CurrentAppleAccount
	$SavedAccounts = @(Get-SavedAppleAccounts)
	$AccountsToProcess = @($OriginalAccount)
	
	# Запрос аккаунтов для выполнения действия:
	if ($script:BatchAllAccountsEnabled -and $SavedAccounts.Count -gt 0) {
		# Список аккаунтов с текущим аккаунтом в начале:
		$AllAccounts = @($OriginalAccount) + @($SavedAccounts | Where-Object { $_ -ne $OriginalAccount })
		
		# Пункты запроса с вариантом всех аккаунтов и отдельными аккаунтами:
		$AccountItems = @("1. $(Get-Lang 'BatchAccountsAll')")
		for ($i = 0; $i -lt $AllAccounts.Count; $i++) {
			# Метка текущего аккаунта:
			$CurrentMark = if ($i -eq 0) { " $(Get-Lang 'AccountCurrent')" } else { "" }
			$AccountItems += "$($i + 2). $(Get-AppleAccountTitle -Account $AllAccounts[$i] -WithStorefront)$CurrentMark"
		}
		
		Separator
		# Заголовок запроса:
		$AccountsTitleKey = if ($Action -eq "Purchase") { "BatchAccountsTitlePurchase" } else { "BatchAccountsTitleDownload" }
		$AccountIndices = Read-NumberSelection -PromptKey $AccountsTitleKey -MaxCount $AccountItems.Count -HintKey 'BatchHintAccounts' -Items $AccountItems
		if ($null -eq $AccountIndices) { return }
		
		# Выбор всех аккаунтов или отдельных аккаунтов:
		if (@($AccountIndices) -contains 1) {
			$AccountsToProcess = $AllAccounts
		} else {
			$AccountsToProcess = @($AccountIndices | Sort-Object | ForEach-Object { $AllAccounts[$_ - 2] })
		}
	}
	
	try {
		foreach ($Account in $AccountsToProcess) {
			# Переход на другой аккаунт:
			if ($Account -ne $script:CurrentAppleAccount) {
				Switch-AppleAccount -Account $Account
				
				# Сохранение названия аккаунта при неудачной попытке получения его данных:
				if ($script:CurrentAppleAccount -eq "UnknownAccount") {
					$script:CurrentAppleAccount = $Account
				}
			}
			
			# Вывод данных текущего аккаунта:
			Show-AuthData
			
			# Пропуск аккаунта при неудачной проверке авторизации:
			if (-not $script:AuthSuccess) {
				Show-Error "ErrorAuthCheck"
				continue
			}
			
			Invoke-AppsBatch -Apps $Apps -Action $Action
		}
	}
	finally {
		# Возврат в исходный аккаунт:
		if ($script:CurrentAppleAccount -ne $OriginalAccount) {
			Switch-AppleAccount -Account $OriginalAccount
		}
	}
}

# Функция определения ID приложений из чисел, значений с id и ссылок:
function Resolve-AppIDInput {
	param ([string]$Value)
	
	# Признак значений после ссылки:
	$AfterLink = $false
	
	# Разделение части ввода по пробелам:
	foreach ($Token in @($Value -split '\s+' | Where-Object { $_ -ne '' })) {
		# Ссылка на приложение до первого пробела:
		if ($Token -match '^https?://') {
			$AfterLink = $true
			
			# Поиск первого числа из 6 и более знаков в ссылке:
			$LinkMatch = [regex]::Match($Token, '\d{6,}')
			$LinkID = if ($LinkMatch.Success) { $LinkMatch.Value } else { $null }
			
			[PSCustomObject]@{ IsLink = $true; ID = $LinkID }
			continue
		}
		
		# ID числом или с id перед числом:
		if ($Token -match '^(?:id)?(\d{6,})$') {
			[PSCustomObject]@{ IsLink = $false; ID = $Matches[1] }
			continue
		}
		
		# Пропуск текста после ссылки:
		if ($AfterLink) { continue }
		
		# Значение, не являющееся ID:
		[PSCustomObject]@{ IsLink = $false; ID = $null }
	}
}

# Функция чтения строки ввода:
function Read-InputLine {
	param ([string]$Prompt)
	
	# Запрос ввода через Read-Host в Windows:
	if ($IsWin) { return "$(Read-Host $Prompt)".Trim() }
	
	# Вывод запроса в виде Read-Host:
	Write-Host $Prompt -NoNewline
	Write-Host ": " -NoNewline
	
	# Возврат цифровой клавиатуры терминала в обычный режим на macOS:
	if ($IsMac -and -not [Console]::IsOutputRedirected) {
		[Console]::Write("`e>")
	}
	
	# Чтение строки ввода:
	$InputLine = [Console]::ReadLine()
	
	# Завершение ввода при закрытом потоке ввода:
	if ($null -eq $InputLine) { return $null }
	
	return $InputLine.Trim()
}

# Функция поиска приложений по названию или ID приложений:
function Search-Apps {
	param (
		[string]$PromptKey
	)
	
	while ($true) {
		Separator
		$SearchPrompt = "$(Get-Lang 'AskAppSearch') $(Get-Lang 'CancelStep')`n"
		$AppName = Read-InputLine -Prompt $SearchPrompt
		
		# Возврат в главное меню при закрытом потоке ввода:
		if ($null -eq $AppName) { return $null }
		
		if ($AppName -eq '0') { return $null }
		
		# Ввод ID через запятую:
		$IDParts = @($AppName.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
		
		if ($IDParts.Count -eq 0) {
			Show-Error "ErrorInvalidInput"
			continue
		}
		
		# Определение ID приложений из чисел, значений с id и ссылок:
		$ParsedInputs = @($IDParts | ForEach-Object { Resolve-AppIDInput -Value $_ })
		$HasLink = @($ParsedInputs | Where-Object { $_.IsLink }).Count -gt 0
		$AllIDs = @($ParsedInputs | Where-Object { $null -eq $_.ID }).Count -eq 0
		
		# Ссылка без числа из 6 и более знаков или ссылка вместе с названием:
		if ($HasLink -and -not $AllIDs) {
			Show-Error "ErrorInvalidInput"
			continue
		}
		
		# Определение ввода ID приложения из 6 и более цифр:
		if ($AllIDs) {
			$IDApps = @()
			
			# Исключение повторно введенных ID:
			foreach ($ID in @($ParsedInputs | ForEach-Object { $_.ID } | Select-Object -Unique)) {
				$AppNames = Resolve-AppDisplayName -AppID $ID
				$IDApps += [PSCustomObject]@{
					ID = $ID
					Name = $AppNames.Final
					Display = $AppNames.Display
				}
			}
			
			return $IDApps
		}
		
		# Инициализация списка из Files/AppsList.txt:
		Initialize-Repo-List
		
		# Шаблон поиска по названию:
		$NamePattern = [regex]::Escape($AppName)
		
		# Поиск в Files/AppsListCustom.txt:
		$FoundApps = New-Object System.Collections.Generic.List[object]
		$CustomIDs = @{}
		foreach ($CustomApp in @(Get-Custom-List)) {
			$CustomIDs[[string]$CustomApp.ID] = $true
			
			if ($CustomApp.Name -match $NamePattern) {
				$FoundApps.Add($CustomApp)
			}
		}
		
		# Поиск в Files/AppsList.txt:
		foreach ($RepoApp in $script:RepoParsedList) {
			if (-not $CustomIDs.ContainsKey([string]$RepoApp.ID) -and $RepoApp.Name -match $NamePattern) {
				$FoundApps.Add($RepoApp)
			}
		}
		
		# Поиск в App Store:
		$SearchTerm = (($AppName -replace '["\\]', ' ') -replace '\s{2,}', ' ').Trim()
		$SearchOutput = ""
		if ($SearchTerm -ne "") {
			$SearchOutput = Invoke-ipatool search $SearchTerm --limit 10 --format json --non-interactive | Out-String
		}
		
		if ($SearchTerm -ne "" -and $LASTEXITCODE -eq 0 -and ![string]::IsNullOrWhiteSpace($SearchOutput)) {
			try {
				$SearchResult = $SearchOutput | ConvertFrom-Json
				
				if ($SearchResult.apps) {
					foreach ($Item in @($SearchResult.apps)) {
						$FoundApps.Add([PSCustomObject]@{
							Name = ConvertTo-Account-AppName -Name ([string]$Item.Name)
							ID = $Item.ID
						})
					}
				}
			} catch { }
		}
		
		# Удаление дублей приложений по ID:
		$FoundApps = @(Remove-Duplicate-IDs -Items $FoundApps.ToArray())
		
		# Возврат к вводу названия/ID при неудачном поиске:
		if ($FoundApps.Count -eq 0) {
			Show-Error "ErrorNoAppsFound"
			continue
		}
		
		# Вывод результатов:
		Separator
		$Counter = 1
		
		$TableData = foreach ($App in $FoundApps) {
			[PSCustomObject]@{
				Num = $Counter++
				Name = Get-ShortText -Text ([string]$App.Name)
				ID = $App.ID
			}
		}
		
		Out-Table -Data $TableData `
			-Headers (Get-Lang "HeaderNum"), (Get-Lang "HeaderAppName"), (Get-Lang "HeaderAppID") `
			-Properties "Num", "Name", "ID"
			
		Separator
		
		# Выбор приложений:
		$HintKey = if ($PromptKey -eq 'AskAppNumPurchase') { 'BatchHintPurchase' } else { 'BatchHintDownload' }
		$Indices = Read-NumberSelection -PromptKey $PromptKey -MaxCount $FoundApps.Count -HintKey $HintKey
		
		# Ввод 0: возврат в главное меню:
		if ($null -eq $Indices) { return $null }
		
		$SelectedApps = @()
		
		foreach ($Index in $Indices) {
			$SelectedApp = $FoundApps[$Index - 1]
			
			$SelectedApps += [PSCustomObject]@{
				ID = $SelectedApp.ID
				Name = $SelectedApp.Name
				Display = $SelectedApp.Name
			}
		}
		
		return $SelectedApps
	}
}

# Функция получения списка выбранных приложений:
function Get-Apps-From-List {
	param (
		[string]$ListMode
	)
	
	$MenuTitle = Get-Lang 'ListMenuTitle'
	
	if ($ListMode -eq "Purchase") {
		$MenuItems = @(
			(Get-Lang 'PopularAppsListMenu')
			(Get-Lang 'NotPurchasedAppsListMenu')
			(Get-Lang 'CustomAppsListMenu')
		)
		$PromptKey = 'AskAppNumPurchase'
		$HintKey = 'BatchHintPurchase'
	} else {
		$MenuItems = @(
			(Get-Lang 'PopularAppsListMenu')
			(Get-Lang 'AccountAppsListMenu')
			(Get-Lang 'DeviceAppsListMenu')
			(Get-Lang 'PlaceholderAppsListMenu')
			(Get-Lang 'CustomAppsListMenu5')
		)
		$PromptKey = 'AskAppNumDownload'
		$HintKey = 'BatchHintDownload'
	}
	
	# Добавление пункта со списком версий для определенной iOS при наличии сохраненных версий в пользовательском списке:
	$CustomIOSMap = $null
	if ($ListMode -eq "Download") {
		$CustomIOSMap = Read-CustomIOSVersionMap
		if (@($CustomIOSMap.IOSVersions).Count -gt 0) {
			$MenuItems += (Get-Lang 'CustomIOSListMenu')
		}
	}
	
	$MenuText = (@("$MenuTitle $(Get-Lang 'CancelStep')") + $MenuItems) -join "`n"
	
	while ($true) {
		# Меню выбора списка приложений:
		$ListChoice = Read-MenuChoice -MenuText "$MenuText`n" -OptionsCount $MenuItems.Count -AllowCancel
		if ($ListChoice -eq '0') { return $null }
		
		$AppItems = @()
		$ShowPurchaseDate = $false
		$ShowDeviceApps = $false
		$CustomIOSMajor = $null
		
		# 1. Список популярных приложений и 2. Список популярных приложений, не приобретенных скриптом:
		if ($ListChoice -eq '1' -or ($ListMode -eq "Purchase" -and $ListChoice -eq '2')) {
			Initialize-Repo-List
			if ($script:RepoParsedList.Count -eq 0) {
				Show-Error "ErrorAppsListLoad"
				Separator
				continue
			}
			
			$AppItems = @($script:RepoParsedList)
			
			# Исключение приложений, приобретенных скриптом на текущем аккаунте:
			if ($ListChoice -eq '2') {
				$PurchasedIDs = Get-PurchasedAppIDs
				$AppItems = @($AppItems | Where-Object { $_.ID -and -not $PurchasedIDs.ContainsKey([string]$_.ID) })
			}
		}
		
		# 2. Список приложений из истории покупок аккаунта Apple (Files/AppsListAccount.txt):
		elseif ($ListMode -ne "Purchase" -and $ListChoice -eq '2') {
			$AccountResult = Get-Account-Apps
			if (!$AccountResult.Success) {
				Separator
				continue
			}
			
			$AppItems = @($AccountResult.Apps)
			$ShowPurchaseDate = $true
		}
		
		# 3. Список приложений, установленных на устройстве и 4. Список сгруженных приложений, установленных на устройстве:
		elseif ($ListMode -ne "Purchase" -and ($ListChoice -eq '3' -or $ListChoice -eq '4')) {
			$DeviceResult = Get-DeviceApps -OnlyPlaceholders:($ListChoice -eq '4')
			if ($DeviceResult.Status -eq "Cancel") { return $null }
			if ($DeviceResult.Status -ne "Ok") {
				Separator
				continue
			}
			
			$AppItems = @($DeviceResult.Apps)
			$ShowDeviceApps = $true
		}
		
		# 3/5. Пользовательский список приложений (Files/AppsListCustom.txt):
		elseif (($ListMode -eq "Purchase" -and $ListChoice -eq '3') -or ($ListMode -ne "Purchase" -and $ListChoice -eq '5')) {
			$CustomList = @(Get-Custom-List)
			if ($CustomList.Count -eq 0) {
				Show-Error "ErrorAppsListCustomEmpty"
				Separator
				continue
			}
			$AppItems = @($CustomList)
		}
		
		# 6. Список версий приложений для определенной iOS:
		elseif ($ListMode -eq "Download" -and $ListChoice -eq '6') {
			Separator
			$CustomIOSMajor = Read-CustomIOSVersion -IOSVersions $CustomIOSMap.IOSVersions
			if ($null -eq $CustomIOSMajor) { return $null }
			
			# Отбор приложений с ID версии для выбранной iOS:
			$AppItems = @(Get-Custom-List | Where-Object { $CustomIOSMap.VersionsByID.ContainsKey([string]$_.ID) -and $CustomIOSMap.VersionsByID[[string]$_.ID].ContainsKey($CustomIOSMajor) })
		}
		
		if ($AppItems.Count -eq 0) {
			Show-Error "ErrorNoAppsFound"
			Separator
			continue
		}
		
		# Подготовка строк таблицы:
		$TableData = @(
			for ($i = 0; $i -lt $AppItems.Count; $i++) {
				$DisplayName = [string]$AppItems[$i].Name
				$SavedEVID = if ($null -ne $CustomIOSMajor) { [string]$CustomIOSMap.VersionsByID[[string]$AppItems[$i].ID][$CustomIOSMajor] } else { '' }
				
				[PSCustomObject]@{
					Num = $i + 1
					Name = [string]$AppItems[$i].Name
					DisplayName = Get-ShortText -Text $DisplayName
					ID = [string]$AppItems[$i].ID
					BundleID = [string]$AppItems[$i].BundleID
					Version = [string]$AppItems[$i].Version
					Kind = [string]$AppItems[$i].Kind
					PurchaseDate = [string]$AppItems[$i].PurchaseDate
					ExternalVersionID = $SavedEVID
				}
			}
		)
		
		Separator
		if ($ShowPurchaseDate) {
			Out-Table -Data $TableData -Headers (Get-Lang "HeaderNum"), (Get-Lang "HeaderAppName"), (Get-Lang "HeaderAppID"), (Get-Lang "HeaderKind"), (Get-Lang "HeaderPurchaseDate") -Properties "Num", "DisplayName", "ID", "Kind", "PurchaseDate"
		} elseif ($ShowDeviceApps) {
			Out-Table -Data $TableData -Headers (Get-Lang "HeaderNum"), (Get-Lang "HeaderAppName"), (Get-Lang "HeaderAppID"), (Get-Lang "HeaderVersion"), (Get-Lang "HeaderBundleID") -Properties "Num", "DisplayName", "ID", "Version", "BundleID"
		} elseif ($null -ne $CustomIOSMajor) {
			Out-Table -Data $TableData -Headers (Get-Lang "HeaderNum"), (Get-Lang "HeaderAppName"), (Get-Lang "HeaderAppID"), (Get-Lang "HeaderVersionID") -Properties "Num", "DisplayName", "ID", "ExternalVersionID"
		} else {
			Out-Table -Data $TableData -Headers (Get-Lang "HeaderNum"), (Get-Lang "HeaderAppName"), (Get-Lang "HeaderAppID") -Properties "Num", "DisplayName", "ID"
		}
		Separator
		
		$SelectedIndices = Read-NumberSelection -PromptKey $PromptKey -MaxCount $TableData.Count -HintKey $HintKey
		if ($null -eq $SelectedIndices) { return $null }
		
		$SelectedApps = @()
		foreach ($Index in $SelectedIndices) {
			$SelectedObject = $TableData[$Index - 1]
			if (![string]::IsNullOrEmpty($SelectedObject.ID) -or ![string]::IsNullOrEmpty($SelectedObject.BundleID)) {
				$SelectedAppName = [string]$SelectedObject.Name
				
				# Вывод названия приложения:
				if ($ListMode -ne "Purchase" -and ($ListChoice -eq '2' -or $ListChoice -eq '3' -or $ListChoice -eq '4') -and ![string]::IsNullOrEmpty([string]$SelectedObject.ID)) {
					$PreferredName = Get-Repo-AppName -AppID ([string]$SelectedObject.ID)
					if (![string]::IsNullOrWhiteSpace($PreferredName)) {
						$SelectedAppName = $PreferredName
					}
				}
				
				$SelectedApps += [PSCustomObject]@{
					ID = $SelectedObject.ID
					BundleID = $SelectedObject.BundleID
					Name = $SelectedAppName
					Display = $SelectedAppName
					ExternalVersionID = [string]$SelectedObject.ExternalVersionID
				}
			}
		}
		return $SelectedApps
	}
}

# Функция проверки минимальной версии iOS:
function Get-iOS-MinVersion {
	$FilesToProcess = Get-ChildItem -LiteralPath $AppsFolderPath -Filter "*.ipa" -File -ErrorAction SilentlyContinue
	
	if (-not $FilesToProcess) {
		Show-Error "ErrorNoApps"
		return $null
	}
	
	Separator
	$Counter = 1
	
	# Присваивание вывода цикла переменной:
	$TableData = foreach ($File in @($FilesToProcess)) {
		$Meta = Get-IPA-Metadata -ipaPath $File.FullName
		$MinOs = if ($Meta) { "$($Meta.MinIOS)" } else { "Error" }
		
		[PSCustomObject]@{
			Num = $Counter++
			DisplayName = Get-ShortText -Text $File.Name
			MinOs = $MinOs
			Platform = if ($Meta) { $Meta.Platform } else { $null }
		}
	}
	
	# Название платформы в заголовке:
	$PlatformNames = @($TableData | ForEach-Object { $_.Platform } | Where-Object { $_ } | Select-Object -Unique)
	if ($PlatformNames.Count -eq 0) {
		$PlatformNames = @("iOS")
	}
	$MinVersionHeader = (Get-Lang "HeaderMinPlatformVersion") -f ($PlatformNames -join "/")
	
	Out-Table -Data @($TableData) -Headers (Get-Lang "HeaderNum"), (Get-Lang "FileName"), $MinVersionHeader -Properties "Num", "DisplayName", "MinOs"
		
	return @($FilesToProcess)
}

# Функция вывода ошибки об отсутствии необходимых файлов:
function Check-RequiredFiles {
	param ([array]$MissingFiles)
	if ($MissingFiles) {
		Show-Error "ErrorMissingFiles"
		$MissingFiles | ForEach-Object { Write-Host "$_" -ForegroundColor DarkRed }
		Separator
		exit
	}
}

# Функция добавления папки с ipatool в PATH текущего процесса:
function Update-PathFolder {
	param ([string]$NewFolder)
	
	$PathSeparator = if ($IsWin) { ';' } else { ':' }
	$PathEntries = $env:Path -split [regex]::Escape($PathSeparator)
	
	# Добавление папки с ipatool в PATH:
	if ($NewFolder -notin $PathEntries) {
		$env:Path = $env:Path + $PathSeparator + $NewFolder
	}
}

# Функция получения списка файлов в папке с ipatool:
function Get-BinaryFiles {
	param ([string]$FolderPath)
	
	# Чтение папки один раз за запуск:
	if (-not $script:BinaryFiles.ContainsKey($FolderPath)) {
		$script:BinaryFiles[$FolderPath] = @(Get-ChildItem -LiteralPath $FolderPath -File -ErrorAction SilentlyContinue)
	}
	
	return $script:BinaryFiles[$FolderPath]
}

# Функция поиска файла в папке с ipatool по маске имени:
function Find-BinaryFile {
	param (
		[string]$FolderPath,
		[string]$Mask
	)
	
	foreach ($BinaryFile in @(Get-BinaryFiles -FolderPath $FolderPath)) {
		if ($BinaryFile.Name -like $Mask) {
			return $BinaryFile
		}
	}
	
	return $null
}

# Функция установки путей к ipatool/ideviceinstaller/idevice_id/ideviceinfo и применения PATH/прав запуска:
function Set-ipatoolBinaryPaths {
	param ([string]$FolderPath)
	
	# Маска имен файлов:
	$FileMask = if ($IsWin) { "*.exe" } else { "*" }
	
	$ipatoolFile = Find-BinaryFile -FolderPath $FolderPath -Mask "ipatool$FileMask"
	$ideviceinstallerFile = Find-BinaryFile -FolderPath $FolderPath -Mask "ideviceinstaller$FileMask"
	$ideviceidFile = Find-BinaryFile -FolderPath $FolderPath -Mask "idevice_id$FileMask"
	$ideviceinfoFile = Find-BinaryFile -FolderPath $FolderPath -Mask "ideviceinfo$FileMask"
	
	if ($ipatoolFile) { $script:ipatoolFilePath = $ipatoolFile.FullName }
	if ($ideviceinstallerFile) { $script:ideviceinstallerFilePath = $ideviceinstallerFile.FullName }
	if ($ideviceidFile) { $script:ideviceidFilePath = $ideviceidFile.FullName }
	if ($ideviceinfoFile) { $script:ideviceinfoFilePath = $ideviceinfoFile.FullName }
	
	if ($IsWin) {
		# Добавление папки с ipatool в PATH текущего процесса:
		Update-PathFolder -NewFolder $FolderPath
	} elseif ($IsMac -or $IsLin) {
		# Снятие карантина на macOS:
		if ($IsMac) {
			xattr -cr "$FolderPath" 2>$null
		}
		
		# Выдача прав на запуск на macOS и Linux:
		foreach ($BinaryFilePath in @($script:ipatoolFilePath, $script:ideviceinstallerFilePath, $script:ideviceidFilePath, $script:ideviceinfoFilePath)) {
			if ($BinaryFilePath) {
				chmod +x "$BinaryFilePath" 2>$null
			}
		}
		
		# Добавление папки с библиотеками в путь поиска библиотек текущего процесса:
		if ($IsMac) {
			$env:DYLD_LIBRARY_PATH = if ($env:DYLD_LIBRARY_PATH) { $FolderPath + ":" + $env:DYLD_LIBRARY_PATH } else { $FolderPath }
		} elseif ($IsLin) {
			$env:LD_LIBRARY_PATH = if ($env:LD_LIBRARY_PATH) { $FolderPath + ":" + $env:LD_LIBRARY_PATH } else { $FolderPath }
		}
	}
}

# Функция проверки наличия необходимых файлов:
function Get-MissingBinaryFiles {
	param ([string]$FolderPath)
	
	$MissingFiles = @()
	
	# Маска имен исполняемых файлов:
	$FileMask = if ($IsWin) { "*.exe" } else { "*" }
	
	# Список необходимых файлов:
	$RequiredPatterns = @(
		"idevice_id$FileMask",
		"ideviceinfo$FileMask",
		"ideviceinstaller$FileMask",
		"ipatool$FileMask",
		"libimobiledevice-1.0*",
		"libplist-2.0*"
	)
	
	foreach ($Pattern in $RequiredPatterns) {
		if (-not (Find-BinaryFile -FolderPath $FolderPath -Mask $Pattern)) {
			$MissingFiles += $Pattern
		}
	}
	
	return $MissingFiles
}

# Функция преобразования версии iOS для сравнения:
function ConvertTo-iOSVersion {
	param ([string]$Text)
	
	if ($Text -notmatch '^\d+(\.\d+){0,3}$') { return $null }
	
	$Parts = @($Text -split '\.')
	while ($Parts.Count -lt 3) { $Parts += '0' }
	
	return [version]($Parts -join '.')
}

# Функция получения аргументов idevice_id, ideviceinfo и ideviceinstaller для работы с устройством по виду подключения:
function Get-NetworkArgs {
	param ([string]$Connection)
	
	if ($Connection -eq "Wi-Fi") { return @("-n") }
	
	return @()
}

# Функция получения списка подключенных устройств:
function Get-ConnectedDevices {
	$Devices = @()
	
	# Путь к ideviceinfo:
	$ideviceinfoFilePath = $script:ideviceinfoFilePath
	
	# Поиск устройств, подключенных по USB и по Wi-Fi:
	foreach ($ConnectionType in @("USB", "Wi-Fi")) {
		$NetworkArgs = @(Get-NetworkArgs -Connection $ConnectionType)
		$DeviceListFlag = if ($ConnectionType -eq "Wi-Fi") { "-n" } else { "-l" }
		$UDIDList = @(& "$script:ideviceidFilePath" $DeviceListFlag 2>$null)
		
		foreach ($UDID in $UDIDList) {
			$UDID = "$UDID".Trim()
			
			# Пропуск пустых строк и строк, не похожих на UDID:
			if ([string]::IsNullOrWhiteSpace($UDID)) { continue }
			if ($UDID -notmatch '^[0-9A-Fa-f][0-9A-Fa-f-]{7,}$') { continue }
			
			# Пропуск устройства, уже найденного по USB:
			if ($Devices.UDID -contains $UDID) { continue }
			
			# Получение имени устройства и версии iOS одним вызовом ideviceinfo:
			$DeviceName = ""
			$DeviceVersion = "?"
			if ($ideviceinfoFilePath) {
				$InfoOutput = (& "$ideviceinfoFilePath" @NetworkArgs -u $UDID 2>$null | Out-String)
				if ($InfoOutput -match '(?m)^DeviceName:[ \t]*([^\r\n]*?)[ \t]*\r?$') { $DeviceName = $Matches[1] }
				if ($InfoOutput -match '(?m)^ProductVersion:[ \t]*(\d+(?:\.\d+)+)[ \t]*\r?$') { $DeviceVersion = $Matches[1] }
			}
			
			# Получение имени устройства через idevice_id при его отсутствии в выводе ideviceinfo:
			if ([string]::IsNullOrWhiteSpace($DeviceName)) {
				$DeviceName = (& "$script:ideviceidFilePath" @NetworkArgs $UDID 2>$null | Out-String).Trim()
			}
			if ([string]::IsNullOrWhiteSpace($DeviceName)) { $DeviceName = "Unknown" }
			
			$Devices += [PSCustomObject]@{
				Num = $Devices.Count + 1
				Name = $DeviceName
				iOSVersion = $DeviceVersion
				UDID = $UDID
				Connection = $ConnectionType
			}
		}
	}
	
	return $Devices
}

# Функция вывода таблицы подключенных устройств:
function Show-DevicesTable {
	param ([array]$Devices)
	
	Out-Table -Data $Devices -Headers (Get-Lang "HeaderNum"), (Get-Lang "HeaderDeviceName"), (Get-Lang "HeaderDeviceiOS"), (Get-Lang "HeaderKind") -Properties "Num", "Name", "iOSVersion", "Connection"
}

# Функция чтения целого числа из массива байт:
function Read-BigEndianInt {
	param (
		[byte[]]$Bytes,
		[int]$Offset,
		[int]$Size
	)
	
	$Value = [long]0
	for ($i = 0; $i -lt $Size; $i++) {
		$Value = ($Value -shl 8) + $Bytes[$Offset + $i]
	}
	
	return $Value
}

# Функция чтения целого числа или строки из binary plist:
function Read-BplistScalar {
	param (
		[byte[]]$Bytes,
		[int]$Position
	)
	
	$Marker = [int]$Bytes[$Position]
	$Type = $Marker -shr 4
	$Info = $Marker -band 0x0F
	
	# Целое число:
	if ($Type -eq 1) {
		$Size = 1 -shl $Info
		if ($Size -gt 8) { return $null }
		
		return (Read-BigEndianInt -Bytes $Bytes -Offset ($Position + 1) -Size $Size)
	}
	
	# Строка ASCII или UTF-16BE:
	if ($Type -eq 5 -or $Type -eq 6) {
		$Length = $Info
		$Start = $Position + 1
		
		# Хранение длины отдельным целым числом, если не помещается в 4 бита:
		if ($Info -eq 0x0F) {
			$LengthSize = 1 -shl ([int]$Bytes[$Position + 1] -band 0x0F)
			$Length = [int](Read-BigEndianInt -Bytes $Bytes -Offset ($Position + 2) -Size $LengthSize)
			$Start = $Position + 2 + $LengthSize
		}
		
		if ($Type -eq 5) {
			return [System.Text.Encoding]::ASCII.GetString($Bytes, $Start, $Length)
		}
		
		return [System.Text.Encoding]::BigEndianUnicode.GetString($Bytes, $Start, $Length * 2)
	}
	
	return $null
}

# Функция получения itemId из iTunesMetadata:
function Get-ItunesItemId {
	param ([byte[]]$Bytes)
	
	if ($null -eq $Bytes -or $Bytes.Length -eq 0) { return $null }
	
	# Binary plist:
	if (Test-BinaryPlist -Bytes $Bytes) {
		$Values = Get-BplistStringValues -Bytes $Bytes -Keys @("itemId")
		if ($Values.ContainsKey("itemId")) { return $Values["itemId"] }
		
		return $null
	}
	
	# XML plist:
	$Text = [System.Text.Encoding]::UTF8.GetString($Bytes)
	if ($Text -match '<key>itemId</key>\s*<integer>(\d+)</integer>') { return $Matches[1] }
	
	return $null
}

# Функция проверки формата binary plist:
function Test-BinaryPlist {
	param ([byte[]]$Bytes)
	
	# Минимальный размер:
	if ($null -eq $Bytes -or $Bytes.Length -lt 40) { return $false }
	
	return ([System.Text.Encoding]::ASCII.GetString($Bytes, 0, 8) -eq "bplist00")
}

# Функция получения позиции объекта в binary plist по номеру объекта:
function Get-BplistObjectPosition {
	param (
		[byte[]]$Bytes,
		[long]$TableOffset,
		[int]$OffsetSize,
		[long]$ObjectIndex
	)
	
	return [int](Read-BigEndianInt -Bytes $Bytes -Offset ([int]($TableOffset + $ObjectIndex * $OffsetSize)) -Size $OffsetSize)
}

# Функция получения строковых значений ключей верхнего уровня из binary plist:
function Get-BplistStringValues {
	param (
		[byte[]]$Bytes,
		[string[]]$Keys
	)
	
	$Values = @{}
	
	try {
		$TrailerStart = $Bytes.Length - 32
		$OffsetSize = [int]$Bytes[$TrailerStart + 6]
		$RefSize = [int]$Bytes[$TrailerStart + 7]
		if ($OffsetSize -lt 1 -or $OffsetSize -gt 8 -or $RefSize -lt 1 -or $RefSize -gt 8) { return $Values }
		
		$ObjectCount = Read-BigEndianInt -Bytes $Bytes -Offset ($TrailerStart + 8) -Size 8
		$TopObject = Read-BigEndianInt -Bytes $Bytes -Offset ($TrailerStart + 16) -Size 8
		$TableOffset = Read-BigEndianInt -Bytes $Bytes -Offset ($TrailerStart + 24) -Size 8
		if ($TopObject -lt 0 -or $TopObject -ge $ObjectCount) { return $Values }
		if ($TableOffset -lt 8 -or ($TableOffset + $ObjectCount * $OffsetSize) -gt $TrailerStart) { return $Values }
		
		$TopPosition = Get-BplistObjectPosition -Bytes $Bytes -TableOffset $TableOffset -OffsetSize $OffsetSize -ObjectIndex $TopObject
		if ($TopPosition -lt 8 -or $TopPosition -ge $TableOffset) { return $Values }
		
		$Marker = [int]$Bytes[$TopPosition]
		if (($Marker -shr 4) -ne 0xD) { return $Values }
		
		# Количество пар ключ-значение и позиция списка ссылок:
		$Count = $Marker -band 0x0F
		$RefsStart = $TopPosition + 1
		if ($Count -eq 0x0F) {
			$CountSize = 1 -shl ([int]$Bytes[$TopPosition + 1] -band 0x0F)
			if ($CountSize -gt 4) { return $Values }
			
			$Count = [int](Read-BigEndianInt -Bytes $Bytes -Offset ($TopPosition + 2) -Size $CountSize)
			$RefsStart = $TopPosition + 2 + $CountSize
		}
		if (($RefsStart + 2 * $Count * $RefSize) -gt $TableOffset) { return $Values }
		
		$WantedKeys = @{}
		foreach ($Key in $Keys) { $WantedKeys[$Key] = $true }
		
		for ($i = 0; $i -lt $Count; $i++) {
			# Номер объекта ключа:
			$KeyRef = [long]0
			$RefPosition = $RefsStart + $i * $RefSize
			for ($j = 0; $j -lt $RefSize; $j++) {
				$KeyRef = ($KeyRef -shl 8) + $Bytes[$RefPosition + $j]
			}
			if ($KeyRef -ge $ObjectCount) { continue }
			
			# Позиция ключа:
			$KeyPosition = [long]0
			$OffsetPosition = [int]($TableOffset + $KeyRef * $OffsetSize)
			for ($j = 0; $j -lt $OffsetSize; $j++) {
				$KeyPosition = ($KeyPosition -shl 8) + $Bytes[$OffsetPosition + $j]
			}
			$KeyPosition = [int]$KeyPosition
			if ($KeyPosition -lt 8 -or $KeyPosition -ge $TableOffset) { continue }
			
			# Ключ:
			$KeyMarker = [int]$Bytes[$KeyPosition]
			if (($KeyMarker -shr 4) -ne 5) { continue }
			
			$KeyLength = $KeyMarker -band 0x0F
			$KeyStart = $KeyPosition + 1
			if ($KeyLength -eq 0x0F) {
				$LengthSize = 1 -shl ([int]$Bytes[$KeyPosition + 1] -band 0x0F)
				if ($LengthSize -gt 4) { continue }
				
				$KeyLength = 0
				for ($j = 0; $j -lt $LengthSize; $j++) {
					$KeyLength = ($KeyLength -shl 8) + $Bytes[$KeyPosition + 2 + $j]
				}
				$KeyStart = $KeyPosition + 2 + $LengthSize
			}
			
			$KeyName = [System.Text.Encoding]::ASCII.GetString($Bytes, $KeyStart, $KeyLength)
			if (!$WantedKeys.ContainsKey($KeyName)) { continue }
			
			# Позиция значения:
			$ValueRef = Read-BigEndianInt -Bytes $Bytes -Offset ($RefsStart + ($Count + $i) * $RefSize) -Size $RefSize
			if ($ValueRef -ge $ObjectCount) { continue }
			
			$ValuePosition = Get-BplistObjectPosition -Bytes $Bytes -TableOffset $TableOffset -OffsetSize $OffsetSize -ObjectIndex $ValueRef
			if ($ValuePosition -lt 8 -or $ValuePosition -ge $TableOffset) { continue }
			
			# Значение из массива:
			$ValueMarker = [int]$Bytes[$ValuePosition]
			if (($ValueMarker -shr 4) -eq 0xA) {
				$ItemCount = $ValueMarker -band 0x0F
				$ItemRefsStart = $ValuePosition + 1
				if ($ItemCount -eq 0x0F) {
					$ItemCountSize = 1 -shl ([int]$Bytes[$ValuePosition + 1] -band 0x0F)
					if ($ItemCountSize -gt 4) { continue }
					
					$ItemCount = [int](Read-BigEndianInt -Bytes $Bytes -Offset ($ValuePosition + 2) -Size $ItemCountSize)
					$ItemRefsStart = $ValuePosition + 2 + $ItemCountSize
				}
				if ($ItemCount -lt 1) { continue }
				
				$ItemRef = Read-BigEndianInt -Bytes $Bytes -Offset $ItemRefsStart -Size $RefSize
				if ($ItemRef -ge $ObjectCount) { continue }
				
				$ValuePosition = Get-BplistObjectPosition -Bytes $Bytes -TableOffset $TableOffset -OffsetSize $OffsetSize -ObjectIndex $ItemRef
				if ($ValuePosition -lt 8 -or $ValuePosition -ge $TableOffset) { continue }
			}
			
			# Строка ASCII, UTF-16BE или целое число:
			$Scalar = Read-BplistScalar -Bytes $Bytes -Position $ValuePosition
			if ($Scalar -is [long] -or ($Scalar -is [string] -and ![string]::IsNullOrWhiteSpace($Scalar))) {
				$Values[$KeyName] = [string]$Scalar
			}
		}
	} catch { }
	
	return $Values
}

# Функция запуска ideviceinstaller:
function Invoke-ideviceinstallerCapture {
	param ([string[]]$Arguments)
	
	$Process = $null
	try {
		$StartInfo = New-Object System.Diagnostics.ProcessStartInfo
		$StartInfo.FileName = $script:ideviceinstallerFilePath
		$StartInfo.Arguments = $Arguments -join " "
		$StartInfo.UseShellExecute = $false
		$StartInfo.CreateNoWindow = $true
		$StartInfo.RedirectStandardOutput = $true
		$StartInfo.RedirectStandardError = $true
		$StartInfo.StandardOutputEncoding = [System.Text.Encoding]::UTF8
		
		$Process = [System.Diagnostics.Process]::Start($StartInfo)
		
		# Параллельное чтение stderr:
		$ErrorTask = $Process.StandardError.ReadToEndAsync()
		$Output = $Process.StandardOutput.ReadToEnd()
		$Process.WaitForExit()
		$null = $ErrorTask.Result
		
		if ($Process.ExitCode -ne 0) { return $null }
		return $Output
	} catch { return $null }
	finally { if ($null -ne $Process) { $Process.Dispose() } }
}

# Функция чтения списка приложений, установленных на устройстве:
function Read-DeviceApps {
	param ($Device)
	
	$ErrorResult = [PSCustomObject]@{ Status = "Error"; Apps = @() }
	$NetworkArgs = @(Get-NetworkArgs -Connection $Device.Connection)
	
	# Запрос Bundle ID, версии, названия, признака сгруженного приложения и iTunesMetadata:
	$InstallerArgs = $NetworkArgs + @("--udid", $Device.UDID, "list", "--user", "--placeholders", "--xml", "--attribute", "CFBundleIdentifier", "--attribute", "CFBundleShortVersionString", "--attribute", "CFBundleVersion", "--attribute", "CFBundleDisplayName", "--attribute", "IsPlaceholder", "--attribute", "iTunesMetadata")
	$XmlOutput = Invoke-ideviceinstallerCapture -Arguments $InstallerArgs
	if ([string]::IsNullOrWhiteSpace($XmlOutput)) { return $ErrorResult }
	
	try {
		$Xml = New-Object System.Xml.XmlDocument
		$Xml.XmlResolver = $null
		$Xml.LoadXml($XmlOutput)
	} catch { return $ErrorResult }
	
	$Apps = New-Object System.Collections.Generic.List[object]
	foreach ($AppNode in $Xml.SelectNodes("/plist/array/dict")) {
		# Чтение пар ключ-значение приложения:
		$Values = @{}
		$KeyNode = $AppNode.FirstChild
		while ($null -ne $KeyNode) {
			$ValueNode = $KeyNode.NextSibling
			if ($KeyNode.LocalName -eq "key" -and $null -ne $ValueNode) {
				$Values[$KeyNode.InnerText.Trim()] = $ValueNode
				$KeyNode = $ValueNode.NextSibling
			} else {
				$KeyNode = $ValueNode
			}
		}
		
		if (-not $Values.ContainsKey("CFBundleIdentifier")) { continue }
		$BundleID = $Values["CFBundleIdentifier"].InnerText.Trim()
		if ([string]::IsNullOrWhiteSpace($BundleID)) { continue }
		
		# Версия приложения:
		$AppVersion = ""
		if ($Values.ContainsKey("CFBundleShortVersionString")) { $AppVersion = $Values["CFBundleShortVersionString"].InnerText.Trim() }
		if ([string]::IsNullOrWhiteSpace($AppVersion) -and $Values.ContainsKey("CFBundleVersion")) { $AppVersion = $Values["CFBundleVersion"].InnerText.Trim() }
		
		$AppName = ""
		if ($Values.ContainsKey("CFBundleDisplayName")) { $AppName = $Values["CFBundleDisplayName"].InnerText.Trim() }
		if ([string]::IsNullOrWhiteSpace($AppName)) { $AppName = $BundleID }
		
		# Признак сгруженного приложения:
		$IsPlaceholder = $Values.ContainsKey("IsPlaceholder") -and $Values["IsPlaceholder"].LocalName -eq "true"
		
		# Определение ID из iTunesMetadata:
		$ItemID = $null
		if ($Values.ContainsKey("iTunesMetadata")) {
			$MetadataNode = $Values["iTunesMetadata"]
			if ($MetadataNode.LocalName -eq "data") {
				try {
					$MetadataBytes = [System.Convert]::FromBase64String(($MetadataNode.InnerText -replace '\s', ''))
					$ItemID = Get-ItunesItemId -Bytes $MetadataBytes
				} catch { $ItemID = $null }
			} elseif ($MetadataNode.LocalName -eq "dict") {
				$ItemNode = $MetadataNode.SelectSingleNode("./key[normalize-space(.)='itemId']/following-sibling::*[1]")
				if ($null -ne $ItemNode) { $ItemID = $ItemNode.InnerText.Trim() }
			}
		}
		
		$AppID = ""
		if ($ItemID -match '^\d{6,}$') { $AppID = [string]$ItemID }
		
		$Apps.Add([PSCustomObject]@{
			Name = $AppName
			BundleID = $BundleID
			Version = $AppVersion
			ID = $AppID
			IsPlaceholder = $IsPlaceholder
		})
	}
	
	return [PSCustomObject]@{
		Status = "Ok"
		Apps = @($Apps | Sort-Object Name, BundleID)
	}
}

# Функция получения списка приложений, установленных на устройстве:
function Get-DeviceApps {
	param ([switch]$OnlyPlaceholders)
	
	$ErrorResult = [PSCustomObject]@{ Status = "Error"; Apps = @() }
	$CancelResult = [PSCustomObject]@{ Status = "Cancel"; Apps = @() }
	
	# Поиск подключенных устройств:
	$Devices = @(Get-ConnectedDevices)
	if ($Devices.Count -eq 0) {
		Show-Error "ErrorNoDevices"
		return $ErrorResult
	}
	
	# Выбор устройства:
	Separator
	Show-DevicesTable -Devices $Devices
	Separator
	
	while ($true) {
		$SelectedDeviceIndices = Read-NumberSelection -PromptKey 'AskDeviceNumApps' -MaxCount $Devices.Count
		if ($null -eq $SelectedDeviceIndices) { return $CancelResult }
		
		# Запрос списка приложений у одного устройства:
		if (@($SelectedDeviceIndices).Count -eq 1) { break }
		
		Show-Error "ErrorInvalidInput"
		Separator
	}
	
	$Device = $Devices[[int]@($SelectedDeviceIndices)[0] - 1]
	
	# Получение списка приложений:
	Separator
	Write-Host (Get-Lang "DeviceAppsListLoad")
	$DeviceAppsResult = Read-DeviceApps -Device $Device
	if ($DeviceAppsResult.Status -ne "Ok") {
		Show-Error "ErrorDeviceAppsRead"
		return $ErrorResult
	}
	
	# Выбор сгруженных приложений:
	if ($OnlyPlaceholders) {
		return [PSCustomObject]@{
			Status = "Ok"
			Apps = @($DeviceAppsResult.Apps | Where-Object { $_.IsPlaceholder })
		}
	}
	
	return $DeviceAppsResult
}

# Функция установки приложений из папки Apps:
function Install-Apps {
	while ($true) {
		# Поиск подключенных устройств:
		$Devices = @(Get-ConnectedDevices)
		if ($Devices.Count -eq 0) {
			Show-Error "ErrorNoDevices"
			return
		}
		
		# Выбор устройств для установки:
		Separator
		Show-DevicesTable -Devices $Devices
		Separator
		
		$SelectedDeviceIndices = Read-NumberSelection -PromptKey 'AskDeviceNum' -MaxCount $Devices.Count -HintKey 'BatchHintInstallDevices'
		if ($null -eq $SelectedDeviceIndices) {
			return
		}
		
		# Получение списка приложений после выбора устройств:
		$ipaFiles = Get-iOS-MinVersion
		if ($null -eq $ipaFiles) {
			return
		}
		
		# Выбор приложений для установки:
		Separator
		$SelectedIndices = Read-NumberSelection -PromptKey 'AskFileNum' -MaxCount $ipaFiles.Count -HintKey 'BatchHintInstallApps'
		if ($null -eq $SelectedIndices) {
			return
		}
		
		$InstallFailed = $false
		
		foreach ($Index in $SelectedIndices) {
			$SelectedFile = $ipaFiles[$Index - 1]
			
			# Минимальная версия iOS приложения:
			$FileMeta = Get-IPA-Metadata -ipaPath $SelectedFile.FullName
			$RequiredVersion = if ($FileMeta) { ConvertTo-iOSVersion $FileMeta.MinIOS } else { $null }
			
			# Установка приложения:
			Separator
			Write-Host "$(Get-Lang 'InstallApp') $($SelectedFile.Name)"
			
			try {
				# Копирование приложения во временный файл:
				Copy-Item -LiteralPath $SelectedFile.FullName -Destination $TempipaFilePath -Force
				
				foreach ($DeviceIndex in $SelectedDeviceIndices) {
					$Device = $Devices[$DeviceIndex - 1]
					$DeviceUDID = $Device.UDID
					
					# Аргументы для взаимодействия с устройством по виду подключения:
					$NetworkArgs = @(Get-NetworkArgs -Connection $Device.Connection)
					
					Separator
					Write-Host "$(Get-Lang 'InstallDevice') $($Device.Name)"
					Separator
					
					# Проверка минимальной версии iOS перед установкой:
					$DeviceVersion = ConvertTo-iOSVersion $Device.iOSVersion
					if ($RequiredVersion -and $DeviceVersion -and $DeviceVersion -lt $RequiredVersion) {
						Write-Host ((Get-Lang 'ErrorDeviceOSVersionTooLow') -f $Device.iOSVersion, $FileMeta.MinIOS) -ForegroundColor DarkRed
						$InstallFailed = $true
						continue
					}
					
					& "$script:ideviceinstallerFilePath" @NetworkArgs --udid $DeviceUDID install $TempipaFilePath
					
					if ($LASTEXITCODE -ne 0) {
						& "$script:ideviceinstallerFilePath" @NetworkArgs --udid $DeviceUDID upgrade $TempipaFilePath
						
						if ($LASTEXITCODE -ne 0) {
							Show-Error "ErrorInstallipa"
							$InstallFailed = $true
						}
					}
				}
			}
			# Удаление временного файла приложения:
			finally {
				Remove-Item -LiteralPath $TempipaFilePath -Force -ErrorAction SilentlyContinue
			}
		}
		
		# Возврат к выбору устройств при ошибке установки:
		if ($InstallFailed) {
			continue
		}
		
		return
	}
}

# Функция открытия ссылки в браузере:
function Open-Url {
	param (
		[string]$Url
	)
	
	try {
		if ($IsWin) {
			Start-Process -FilePath $Url -ErrorAction Stop
		} elseif ($IsMac) {
			Start-Process -FilePath "open" -ArgumentList $Url -ErrorAction Stop
		} elseif ($IsLin) {
			Start-Process -FilePath "xdg-open" -ArgumentList $Url -ErrorAction Stop
		}
		return $true
	} catch { return $false }
}

# Функция проверки обновлений:
function Check-Update {
	try {
		# Результат запроса:
		$LatestRelease = $null
		$ReleaseBytes = Get-StartupResponse -Task $script:StartupRequests.Release
		if ($null -ne $ReleaseBytes) {
			try {
				$LatestRelease = [System.Text.Encoding]::UTF8.GetString($ReleaseBytes) | ConvertFrom-Json
			} catch { $LatestRelease = $null }
		}
		
		if (-not ($LatestRelease -and $LatestRelease.tag_name)) {
			Show-Error "ErrorUpdateCheck"
			return
		}
		
		# Извлечение числа из версии:
		$LatestVersion = [regex]::Match($LatestRelease.tag_name, '\d+(\.\d+)+').Value
		$CurrentVersion = [regex]::Match($ScriptVersion, '\d+(\.\d+)+').Value
		
		# Определение бета-версий по букве b в конце версии:
		$IsBetaVersion = $ScriptVersion -match 'b$'
		$IsLatestBeta = "$($LatestRelease.tag_name)" -match 'b$'
		
		# Проверка наличия обновления или выхода релиза для бета-версии:
		$UpdateAvailable = $false
		if ($LatestVersion -and $CurrentVersion) {
			$LatestVersionObject = [version]$LatestVersion
			$CurrentVersionObject = [version]$CurrentVersion
			$UpdateAvailable = ($LatestVersionObject -gt $CurrentVersionObject) -or ($IsBetaVersion -and -not $IsLatestBeta -and $LatestVersionObject -eq $CurrentVersionObject)
		}
		
		if ($UpdateAvailable) {
			Separator
			$UpdateMenuText = Format-MenuText -Title ((Get-Lang 'UpdateAvailableTitle') -f $LatestRelease.tag_name) -Items @((Get-Lang 'Menu1Yes'), (Get-Lang 'Menu2No'))
			$Choice = Read-MenuChoice -MenuText $UpdateMenuText -OptionsCount 2
			if ($Choice -eq '1') {
				
				# Ссылка на страницу релизов:
				$ReleasesUrl = "https://github.com/kda2495/IPA_Downloader/releases"
				
				# Вывод ссылки при ошибке открытия в браузере:
				if (-not (Open-Url $ReleasesUrl)) {
					Show-Error "ErrorOpenUrl"
					Separator
					Write-Host (Get-Lang "Link") $ReleasesUrl
					Separator
				}
				exit
			}
		}
	} catch { Show-Error "ErrorUpdateCheck" }
}

# Функция вывода баннера с текущим режимом работы и версией скрипта:
function Show-ModeBanner {
	Separator
	
	if ($script:WorkMode -eq "Installer") {
		Write-Host "IPA_Installer $ScriptVersion"
	} else {
		$ipatoolFileName = if ($script:ipatoolFilePath) {
			Split-Path -Leaf $script:ipatoolFilePath
		} else {
			$Filter = if ($IsWin) { "ipatool*.exe" } else { "ipatool*" }
			$FoundFile = Find-BinaryFile -FolderPath $script:BinaryFolderPath -Mask $Filter
			if ($FoundFile) { $FoundFile.Name } else { "ipatool" }
		}
		
		Write-Host "IPA_Downloader $ScriptVersion ($ipatoolFileName)"
	}
	
	# Вывод сообщения с информацией о системе и используемой версии PowerShell:
	Show-SystemInfo
	
	# Вывод сообщения об используемом прокси-сервере:
	if ($script:SystemProxyUrl) {
		Separator
		Write-Host "$(Get-Lang "ProxyUsed") $($script:SystemProxyUrl)"
	}
	
	# Вывод сообщения о включенном режиме разработчика:
	if ($script:IsDebugEnabled) {
		Separator
		Write-Host (Get-Lang "DebugEnabled")
	}
}

# Функция открытия банки для чаевых:
function Open-TipJar {
	# Ссылка на банку с чаевыми:
	$TipJarUrl = "https://pay.cloudtips.ru/p/93c0b094"
	
	# Вывод ссылки при ошибке открытия в браузере:
	if (-not (Open-Url $TipJarUrl)) {
		Show-Error "ErrorOpenUrl"
		Separator
		Write-Host (Get-Lang "Link") $TipJarUrl
	}
	
	Separator
	Write-Host (Get-Lang "TipJar")
}

# Функция смены языка:
function Switch-Language {
	$script:CurrentLang = if ($script:CurrentLang -eq "RU") { "EN" } else { "RU" }
	Set-Setting -Key "Language" -Value $script:CurrentLang
	Separator
	Write-Host (Get-Lang "LanguageChanged")
}

# Функция включения/отключения режима разработчика:
function Switch-DebugMode {
	$script:IsDebugEnabled = -not $script:IsDebugEnabled
	Set-Setting -Key "DebugEnabled" -Value $script:IsDebugEnabled
	Separator
	if ($script:IsDebugEnabled) {
		Write-Host (Get-Lang "DebugEnabled")
	} else {
		Write-Host (Get-Lang "DebugDisabled")
	}
}

# Функция первоначальной настройки:
function Invoke-SetupWizard {
	# Удаление файлов авторизации:
	if (!(Test-Path -LiteralPath $LoginFilePath)) {
		Clear-ActiveAccountFiles
	}
	
	# Запрос выбора языка:
	Separator
	$LanguageMenu = Format-MenuText -Title (Get-Lang 'LanguageMenuTitle') -Items (1..2 | ForEach-Object { Get-Lang "LanguageMenu$_" })
	$LanguageChoice = Read-MenuChoice -MenuText $LanguageMenu -OptionsCount 2
	$script:CurrentLang = if ($LanguageChoice -eq '1') { "RU" } else { "EN" }
	
	# Сохранение выбранного языка:
	Set-Setting -Key "Language" -Value $script:CurrentLang
	
	# Установка режима IPA_Downloader по умолчанию:
	$script:WorkMode = "Downloader"
	
	# Сохранение глобальных переменных:
	Set-Settings -Values ([ordered]@{
		"Mode" = $script:WorkMode
		"KeychainEnabled" = $script:KeychainEnabled
		"BatchAllAccountsEnabled" = $script:BatchAllAccountsEnabled
		"UpdateCheckEnabled" = $script:UpdateCheckEnabled
		"IpatoolMaxParallel" = $script:IpatoolMaxParallel
		"FinalAppNameID" = $script:FinalAppNameID
		"FinalAppNameMinIOS" = $script:FinalAppNameMinIOS
		"FinalAppNameAccount" = $script:FinalAppNameAccount
	})
}

# Функция отображения текущей операционной системы и версии PowerShell:
function Show-SystemInfo {
	# Операционная система:
	Separator
	Write-Host "$OSVersion"
	
	# Версия PowerShell:
	Write-Host "PowerShell $PSVersion"
}

# Проверка наличия базовых папок:
foreach ($Dir in @($AppsFolderPath, $FilesFolderPath, $MainAppFolderPath)) {
	if (!(Test-Path -LiteralPath $Dir)) {
		$null = New-Item -Path $Dir -ItemType "Directory"
	}
}

# Создание пустого файла Files/AppsListCustom.txt:
Initialize-Custom-List-File

# Удаление временных файлов при запуске:
Get-ChildItem -LiteralPath $PSScriptRoot -Filter "*.ipa.*" -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
Get-ChildItem -LiteralPath $PSScriptRoot -Filter "*.pkg.tmp.*" -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
if (Test-Path -LiteralPath $AppsListTempPath) { Remove-Item -LiteralPath $AppsListTempPath -Force -ErrorAction SilentlyContinue }
if (Test-Path -LiteralPath $WarningTempPath) { Remove-Item -LiteralPath $WarningTempPath -Force -ErrorAction SilentlyContinue }
if (Test-Path -LiteralPath $TempipaFilePath) { Remove-Item -LiteralPath $TempipaFilePath -Force -ErrorAction SilentlyContinue }

# Функция режима IPA_Installer:
function Invoke-InstallerMode {
	# Удаление файлов авторизации:
	Clear-ActiveAccountFiles
	
	while ($true) {
		# Вывод меню IPA_Installer:
		Separator
		$InstallerMenu = Format-MenuText -Title (Get-Lang 'MenuTitle') -Items (1..7 | ForEach-Object { Get-Lang "InstallerMenu$_" })
		$SwitchValue = Read-InputLine -Prompt $InstallerMenu
		
		# Завершение работы при закрытом потоке ввода:
		if ($null -eq $SwitchValue) { exit }
		
		switch ($SwitchValue) {
			
			# 1. Проверка минимальной версии iOS для приложений в папке Apps:
			"1" { $null = Get-iOS-MinVersion }
			
			# 2. Установка приложений из папки Apps:
			"2" { Install-Apps }
			
			# 3. Включить/отключить режим разработчика:
			"3" { Switch-DebugMode }
			
			# 4. Поблагодарить разработчика:
			"4" { Open-TipJar }
			
			# 5. Перейти в режим IPA_Downloader (загрузка и установка приложений):
			"5" {
				$script:WorkMode = "Downloader"
				return
			}
			
			# 6. Сменить язык (Change Language):
			"6" { Switch-Language }
			
			# 7. Выход из скрипта:
			"7" { exit }
			
			# Неверный ввод:
			default { Show-Error "ErrorInvalidInput" }
		}
	}
}

# Функция проверки доступности прокси-сервера:
function Test-ProxyReachable {
	param ([string]$ProxyUrl)
	
	$Client = New-Object System.Net.Sockets.TcpClient
	
	try {
		$ProxyUri = [System.Uri]$ProxyUrl
		$Port = if ($ProxyUri.Port -gt 0) { $ProxyUri.Port } else { 1080 }
		
		# Ожидание подключения:
		$Connect = $Client.BeginConnect($ProxyUri.Host, $Port, $null, $null)
		if (-not $Connect.AsyncWaitHandle.WaitOne(1000)) { return $false }
		
		# Завершение подключения:
		$Client.EndConnect($Connect)
		return $true
	} catch {
		return $false
	} finally {
		$Client.Close()
	}
}

# Функция получения данных о прокси-сервере:
function Get-SystemProxyUrl {
	# Прокси-сервер в переменных окружения:
	foreach ($Name in @("HTTPS_PROXY", "https_proxy", "ALL_PROXY", "all_proxy")) {
		if (![string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($Name))) { return $null }
	}
	
	# Адрес Apple, для которого определяется необходимость использования прокси-сервера:
	$ProbeUri = [System.Uri]"https://buy.itunes.apple.com/"
	$ProxyUrl = $null
	
	try {
		# Системный прокси-сервер:
		$ProxyUri = [System.Net.WebRequest]::GetSystemWebProxy().GetProxy($ProbeUri)
		
		# Использование исходного адреса при отключенном прокси-сервере:
		if ($ProxyUri -and $ProxyUri.Host -ne $ProbeUri.Host) {
			$Scheme = if ($ProxyUri.Scheme -like "socks*") { "socks5h" } else { $ProxyUri.Scheme }
			$ProxyUrl = "${Scheme}://$($ProxyUri.Authority)"
		}
	} catch { $ProxyUrl = $null }
	
	# SOCKS-прокси:
	if (-not $ProxyUrl -and $IsWin) {
		try {
			$InetSettings = Get-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings" -ErrorAction Stop
			
			if ($InetSettings.ProxyEnable -eq 1 -and $InetSettings.ProxyServer -match '(?:^|;)socks=(?:\w+://)?([^;\s]+)') {
				$SocksServer = $Matches[1]
				
				# Исключения из списка ProxyOverride не проксируются:
				$BypassList = @("$($InetSettings.ProxyOverride)" -split ";" | Where-Object { $_.Trim() -and ($ProbeUri.Host -like $_.Trim()) })
				if ($BypassList.Count -eq 0) {
					$ProxyUrl = "socks5h://$SocksServer"
				}
			}
		} catch { $ProxyUrl = $null }
	}
	
	# Использование прокси-сервера при его доступности:
	if ($ProxyUrl -and (Test-ProxyReachable $ProxyUrl)) { return $ProxyUrl }
	
	return $null
}

# Функция запуска ipatool c аргументами:
function Invoke-ipatool {
	$ipatoolArgs = @(Get-ipatoolArguments -Arguments $args)
	
	# Определение прокси-сервера:
	$IsLocalCommand = $ipatoolArgs.Count -ge 2 -and $ipatoolArgs[0] -eq "auth" -and $ipatoolArgs[1] -in @("info", "revoke")
	$ProxyUrl = if ($IsLocalCommand) { $null } else { $script:SystemProxyUrl }
	
	# Вывод информации о прокси-сервере:
	Show-ProxyInfo -ProxyUrl $ProxyUrl
	
	# Имена переменных окружения с прокси-сервером:
	$ProxyVars = if ($IsWin) { @("HTTPS_PROXY", "HTTP_PROXY") } else { @("https_proxy", "http_proxy") }
	$OldValues = @{}
	
	try {
		# Передача прокси-сервера:
		if ($ProxyUrl) {
			foreach ($Name in $ProxyVars) {
				$OldValues[$Name] = [Environment]::GetEnvironmentVariable($Name)
				[Environment]::SetEnvironmentVariable($Name, $ProxyUrl)
			}
		}
		
		# Запуск ipatool с переданными аргументами:
		& "$script:ipatoolFilePath" @ipatoolArgs
	} finally {
		# Возврат прежних значений переменных окружения:
		foreach ($Name in $OldValues.Keys) {
			[Environment]::SetEnvironmentVariable($Name, $OldValues[$Name])
		}
	}
}

# Функция формирования аргументов запуска ipatool:
function Get-ipatoolArguments {
	param ([object[]]$Arguments)
	
	$ipatoolArgs = @($Arguments)
	
	# Добавление параметра --keychain-passphrase при $script:KeychainEnabled = $true:
	if ($script:KeychainEnabled) {
		$ipatoolArgs += "--keychain-passphrase", $script:Kp
	}
	
	# Добавление флага --debug при включении режима разработчика:
	if ($script:IsDebugEnabled) {
		$ipatoolArgs += "--debug"
	}
	
	return $ipatoolArgs
}

# Функция вывода информации о прокси-сервере:
function Show-ProxyInfo {
	param ([string]$ProxyUrl)
	
	if ($ProxyUrl) {
		Separator
		Write-Host "$(Get-Lang "ProxyUsed") $ProxyUrl"
		Separator
	}
}

# Функция формирования аргумента командной строки процесса:
function ConvertTo-ProcessArgument {
	param ([string]$Value)
	
	if ($Value -ne "" -and $Value -notmatch '[\s"]') { return $Value }
	
	return '"' + ($Value -replace '"', '\"') + '"'
}

# Функция параллельного запуска ipatool с несколькими наборами аргументов:
function Invoke-ipatoolParallel {
	param (
		[object[]]$ArgumentSets,
		[int]$MaxParallel = $script:IpatoolMaxParallel
	)
	
	$Total = @($ArgumentSets).Count
	
	# Результаты по умолчанию для процессов, которые не удалось запустить:
	$Results = New-Object 'object[]' $Total
	for ($i = 0; $i -lt $Total; $i++) {
		$Results[$i] = [PSCustomObject]@{ ExitCode = -1; Output = ""; ErrorText = "" }
	}
	if ($Total -eq 0) { return $Results }
	
	# Прокси-сервер для передачи в окружение процессов:
	$ProxyUrl = $script:SystemProxyUrl
	$ProxyVars = if ($IsWin) { @("HTTPS_PROXY", "HTTP_PROXY") } else { @("https_proxy", "http_proxy") }
	Show-ProxyInfo -ProxyUrl $ProxyUrl
	
	$Limit = [Math]::Max($MaxParallel, 1)
	$WorkingDirectory = (Get-Location -PSProvider FileSystem).ProviderPath
	$Running = @{}
	$NextIndex = 0
	
	try {
		while ($NextIndex -lt $Total -or $Running.Count -gt 0) {
			# Запуск процессов до достижения лимита одновременных процессов:
			while ($NextIndex -lt $Total -and $Running.Count -lt $Limit) {
				$StartInfo = New-Object System.Diagnostics.ProcessStartInfo
				$StartInfo.FileName = $script:ipatoolFilePath
				$StartInfo.Arguments = (@(Get-ipatoolArguments -Arguments @($ArgumentSets[$NextIndex])) | ForEach-Object { ConvertTo-ProcessArgument -Value ([string]$_) }) -join " "
				$StartInfo.WorkingDirectory = $WorkingDirectory
				$StartInfo.UseShellExecute = $false
				$StartInfo.CreateNoWindow = $true
				$StartInfo.RedirectStandardOutput = $true
				$StartInfo.RedirectStandardError = $true
				$StartInfo.StandardOutputEncoding = [System.Text.Encoding]::UTF8
				$StartInfo.StandardErrorEncoding = [System.Text.Encoding]::UTF8
				
				# Передача прокси-сервера в окружение процесса:
				if ($ProxyUrl) {
					foreach ($Name in $ProxyVars) { $StartInfo.EnvironmentVariables[$Name] = $ProxyUrl }
				}
				
				try {
					$Process = [System.Diagnostics.Process]::Start($StartInfo)
					$Running[$NextIndex] = [PSCustomObject]@{
						Process = $Process
						OutputTask = $Process.StandardOutput.ReadToEndAsync()
						ErrorTask = $Process.StandardError.ReadToEndAsync()
					}
				} catch { }
				
				$NextIndex++
			}
			
			# Получение результатов завершенных процессов:
			foreach ($Index in @($Running.Keys)) {
				$Item = $Running[$Index]
				if (-not ($Item.Process.HasExited -and $Item.OutputTask.IsCompleted -and $Item.ErrorTask.IsCompleted)) { continue }
				
				$Results[$Index] = [PSCustomObject]@{
					ExitCode = $Item.Process.ExitCode
					Output = $Item.OutputTask.Result
					ErrorText = $Item.ErrorTask.Result
				}
				
				# Вывод ошибок процесса в режиме разработчика:
				if ($script:IsDebugEnabled -and -not [string]::IsNullOrWhiteSpace($Results[$Index].ErrorText)) {
					Write-Host ($Results[$Index].ErrorText.TrimEnd())
				}
				
				$Item.Process.Dispose()
				$Running.Remove($Index)
			}
			
			if ($Running.Count -gt 0) { Start-Sleep -Milliseconds 50 }
		}
	} finally {
		# Завершение запущенных процессов при прерывании выполнения:
		foreach ($Item in @($Running.Values)) {
			try { if (-not $Item.Process.HasExited) { $Item.Process.Kill() } } catch { }
			$Item.Process.Dispose()
		}
	}
	
	return $Results
}

# Функция инициализации keychain-passphrase:
function Initialize-KeychainPassphrase {
	$KeychainFilePath = Join-Path -Path $ipatoolHomePath -ChildPath "keychain-passphrase"
	
	# Формирование пустой keychain-passphrase на macOS, Linux или при $script:KeychainEnabled = $false:
	$script:Kp = ""
	
	# Инициализация keychain-passphrase на Windows при $script:KeychainEnabled = $true:
	if ($IsWin -and $script:KeychainEnabled) {
		# Чтение сохраненного ключа:
		if (Test-Path -LiteralPath $KeychainFilePath) {
			try {
				$SecureKp = (Get-Content -LiteralPath $KeychainFilePath -Raw).Trim() | ConvertTo-SecureString -ErrorAction Stop
				$script:Kp = [System.Net.NetworkCredential]::new("", $SecureKp).Password
			} catch { $script:Kp = "" }
		}
		
		# Формирование нового случайного ключа при отсутствии или повреждении сохраненного:
		if ([string]::IsNullOrEmpty($script:Kp)) {
			$script:Kp = [guid]::NewGuid().ToString("N")
		}
	}
	
	# Удаление файла keychain-passphrase при $script:KeychainEnabled = $false:
	if (!$script:KeychainEnabled) {
		Remove-Item -LiteralPath $KeychainFilePath -Force -ErrorAction SilentlyContinue
	}
}

# Функция проверки авторизации при запуске:
function Confirm-AppleAuthAtStartup {
	# Проверка осуществленного входа с аккаунтом Apple:
	if (Test-Path -LiteralPath $LoginFilePath) {
		Get-Current-AppleAccount
		
		# Проверка авторизации:
		if (!$script:AuthSuccess) {
			Resolve-AppleAuthProblem
		}
	}
	
	# Выбор сохраненных аккаунтов при отсутствии файла login в папке .ipatool:
	if (!(Test-Path -LiteralPath $LoginFilePath) -and @(Get-SavedAppleAccounts).Count -gt 0) {
		Restore-SavedAppleAccountAtStartup
	}
}

# Функция меню входа в аккаунт Apple:
function Invoke-LoginMenu {
	while (!(Test-Path -LiteralPath $LoginFilePath)) {
		# Удаление файлов авторизации:
		Clear-ActiveAccountFiles
		
		# Вывод меню:
		Separator
		$LoginMenu = Format-MenuText -Title (Get-Lang 'MenuTitle') -Items (1..5 | ForEach-Object { Get-Lang "LoginMenu$_" })
		$LoginChoice = Read-InputLine -Prompt $LoginMenu
		
		# Завершение работы при закрытом потоке ввода:
		if ($null -eq $LoginChoice) { exit }
		
		switch ($LoginChoice) {
			# 1. Войти в аккаунт Apple:
			"1" { Connect-AppleAccount }
			
			# 2. Перейти в режим IPA_Installer (только установка приложений):
			"2" {
				$script:WorkMode = "Installer"
				Set-Setting -Key "Mode" -Value "Installer"
				return
			}
			
			# 3. Включить/отключить режим разработчика:
			"3" { Switch-DebugMode }
			
			# 4. Поблагодарить разработчика:
			"4" { Open-TipJar }
			
			# 5. Сменить язык (Change Language):
			"5" { Switch-Language }
			
			# Неверный ввод:
			default { Show-Error "ErrorInvalidInput" }
		}
	}
}

# Функция меню IPA_Downloader:
function Invoke-DownloaderMenu {
	while (Test-Path -LiteralPath $LoginFilePath) {
		# Вывод данных текущего аккаунта Apple:
		Separator
		Write-Host (Get-Lang "AuthSuccess")
		Write-Host (Get-Lang "AuthData")
		Invoke-ipatool auth info
		
		# Вывод меню IPA_Downloader:
		Separator
		$MainMenu = Format-MenuText -Title (Get-Lang 'MenuTitle') -Items (1..13 | ForEach-Object { Get-Lang "DownloaderMenu$_" })
		$SwitchValue = Read-InputLine -Prompt $MainMenu
		
		# Завершение работы при закрытом потоке ввода:
		if ($null -eq $SwitchValue) { exit }
		
		switch ($SwitchValue) {
			
			# 1. Поиск приложений по названию, ID или ссылке с ID и покупка (без загрузки):
			"1" { Invoke-AccountsBatch -Apps (Search-Apps -PromptKey 'AskAppNumPurchase') -Action "Purchase" }
			
			# 2. Поиск приложений по названию, ID или ссылке с ID и загрузка последней версии:
			"2" { Invoke-AccountsBatch -Apps (Search-Apps -PromptKey 'AskAppNumDownload') -Action "Download" }
			
			# 3. Поиск приложений по названию, ID или ссылке с ID и загрузка (с выбором версии):
			"3" { Invoke-AccountsBatch -Apps (Search-Apps -PromptKey 'AskAppNumDownload') -Action "DownloadVersion" }
			
			# 4. Выбор готового списка приложений и покупка (без загрузки):
			"4" {
				Separator
				Invoke-AccountsBatch -Apps (Get-Apps-From-List -ListMode "Purchase") -Action "Purchase"
			}
			
			# 5. Выбор готового списка приложений и загрузка последней версии:
			"5" {
				Separator
				Invoke-AccountsBatch -Apps (Get-Apps-From-List -ListMode "Download") -Action "Download"
			}
			
			# 6. Выбор готового списка приложений и загрузка (с выбором версии):
			"6" {
				Separator
				Invoke-AccountsBatch -Apps (Get-Apps-From-List -ListMode "DownloadVersion") -Action "DownloadVersion"
			}
			
			# 7. Проверка минимальной версии iOS для приложений в папке Apps:
			"7" { $null = Get-iOS-MinVersion }
			
			# 8. Установка приложений из папки Apps:
			"8" { Install-Apps }
			
			# 9. Операции с аккаунтом Apple (добавление, смена, выход):
			"9" {
				Invoke-AccountMenu
				
				# Выход из всех аккаунтов:
				if ($null -eq $script:WorkMode) { return }
			}
			
			# 10. Включить/отключить режим разработчика:
			"10" { Switch-DebugMode }
			
			# 11. Поблагодарить разработчика:
			"11" { Open-TipJar }
			
			# 12. Сменить язык (Change Language):
			"12" { Switch-Language }
			
			# 13. Выход из скрипта:
			"13" { exit }
			
			# Неверный ввод:
			default { Show-Error "ErrorInvalidInput" }
		}
	}
}

# Функция режима IPA_Downloader:
function Invoke-DownloaderMode {
	# Инициализация keychain-passphrase:
	Initialize-KeychainPassphrase
	
	# Удаление файла adi-state из папок сохраненных аккаунтов:
	Remove-SavedAccountsAdiState
	
	# Проверка авторизации:
	Confirm-AppleAuthAtStartup
	
	# Вход в аккаунт Apple:
	Invoke-LoginMenu
	
	# Выход из режима IPA_Downloader при переходе в режим IPA_Installer:
	if ($script:WorkMode -eq "Installer") { return }
	
	# Сохранение настроек режима IPA_Downloader после успешной авторизации с аккаунтом Apple:
	Set-Settings -Values ([ordered]@{
		"Language" = $script:CurrentLang
		"Mode" = "Downloader"
		"KeychainEnabled" = $script:KeychainEnabled
		"BatchAllAccountsEnabled" = $script:BatchAllAccountsEnabled
		"UpdateCheckEnabled" = $script:UpdateCheckEnabled
		"IpatoolMaxParallel" = $script:IpatoolMaxParallel
		"FinalAppNameID" = $script:FinalAppNameID
		"FinalAppNameMinIOS" = $script:FinalAppNameMinIOS
		"FinalAppNameAccount" = $script:FinalAppNameAccount
	})
	
	# Основной цикл:
	Invoke-DownloaderMenu
}

# Главный рабочий цикл:
$script:UpdateChecked = $false
$script:RemoteFilesInitialized = $false
$script:DependenciesChecked = $false

# Определение прокси-сервера:
$script:SystemProxyUrl = Get-SystemProxyUrl

while ($true) {
	
	# Вызов первоначальной настройки при отсутствии сохраненного режима работы:
	if ($null -eq $script:WorkMode) {
		Invoke-SetupWizard
	}
	
	# Вывод баннера с текущим режимом работы и проверка обновлений:
	Show-ModeBanner
	if (-not $script:UpdateChecked) {
		if ($script:UpdateCheckEnabled) {
			Check-Update
		}
		$script:UpdateChecked = $true
	}
	
	# Загрузка файлов из репозитория и вывод предупреждения:
	if (-not $script:RemoteFilesInitialized) {
		Initialize-RemoteFiles
		Show-WarningMsg
		$script:RemoteFilesInitialized = $true
	}
	
	# Проверка наличия необходимых файлов под текущую операционную систему и архитектуру:
	if (-not $script:DependenciesChecked) {
		# Проверка наличия папки с файлами под текущую систему и архитектуру:
		if (-not (Test-Path -LiteralPath $script:BinaryFolderPath)) {
			$AvailableFolders = @(Get-ChildItem -LiteralPath $MainAppFolderPath -Directory -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name)
			Separator
			Write-Host ((Get-Lang "ErrorUnsupportedArch") -f $script:ArchSubFolder, ($AvailableFolders -join ", ")) -ForegroundColor DarkRed
			Separator
			exit
		}
		
		$MissingFiles = Get-MissingBinaryFiles -FolderPath $script:BinaryFolderPath
		Check-RequiredFiles -MissingFiles $MissingFiles
		Set-ipatoolBinaryPaths -FolderPath $script:BinaryFolderPath
		$script:DependenciesChecked = $true
	}
	
	# Запуск выбранного режима работы:
	if ($script:WorkMode -eq "Installer") {
		Invoke-InstallerMode
	} elseif ($script:WorkMode -eq "Downloader") {
		Invoke-DownloaderMode
	}
}