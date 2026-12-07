### Admin check and elevation - found from stackoverflow
$myWindowsID=[System.Security.Principal.WindowsIdentity]::GetCurrent()
$myWindowsPrincipal=new-object System.Security.Principal.WindowsPrincipal($myWindowsID)
$adminRole=[System.Security.Principal.WindowsBuiltInRole]::Administrator
 if ($myWindowsPrincipal.IsInRole($adminRole)){
    $Host.UI.RawUI.WindowTitle = $myInvocation.MyCommand.Definition + "(Elevated)"
    $Host.UI.RawUI.BackgroundColor = "DarkBlue"
    clear-host
}
 else{
    $newProcess = new-object System.Diagnostics.ProcessStartInfo "PowerShell";
    $newProcess.Arguments = $myInvocation.MyCommand.Definition;
    $newProcess.Verb = "runas";
    [System.Diagnostics.Process]::Start($newProcess);
    exit
}

### MAIN CODE BELOW	
Start-Transcript -Path "C:\TosiReset\tosireset.log" -Append # Feel free to change this path.
# The logging is useful in cases where you create a recurring task and want to see any diagnostic information.

### Global HWID "consts"
### Change to be able to identify your Tosi initially.
$hwid1 = ""
$hwid2 = "" # second is optional. sometimes the keys have two associated hwids.

### Check Device Manager for Tosi Network Adapter
function check-network{
	$tosidevs = get-pnpdevice -friendlyname "Tosibox*"
	foreach($device in $tosidevs){
		if($device -eq $null){
			write-host "Tosi Network Adapter not found in Device Manager" -foregroundcolor Red
			return $false
		}
		elseif($device.status -ne "OK"){
			write-host "Error found in Network Device" -foregroundcolor Red
			return $false
		}
		else{
			write-host "No Error found in Network Device" -foregroundcolor Green
			return $true
		}
	}
}
### Check USB port for Tosi Key
function check-usb{
	write-host "Searching for Tosikey on USB devices..."
	$usbstorage_foundflag = $false 
	$usbdevs = get-pnpdevice -class USB | where-object {$_.HardwareID} | select-object Name, HardwareId, status
	foreach($device in $usbdevs){
		if($device.name -eq "USB Mass Storage Device" -and $device.Status -eq "OK"){$usbstorage_foundflag = $true}
		foreach($hwid in $device.HardwareId){
			if($hwid -eq $hwid1 -or $hwid -eq $hwid2){ #optionally remove "-or $hwid -eq $hwid2" to just find 1 hwid.
				write-host "Tosikey is present/plugged in" -foregroundcolor Green
				return $true
			}
		}
	}
	write-host "Tosikey not found on USB ports." -foregroundcolor Red
	if($usbstorage_foundflag -eq $true){
		write-host "(?) Found a functioning USB Mass Storage Device plugged in with status OK." -foregroundcolor yellow
	}
	return $false
}

### Check for tosi service, and see if Running
function check-service{
	$tosiserv = get-service "tosi*"
	if($tosiserv -eq $null){
		write-host "Tosi service not found." -foregroundcolor red
		return $false
	}
	else{
		if($tosiserv.status -ne "Running"){
			write-host "Tosi service found, but was not running." -foregroundcolor yellow
			return $false
		}
	}
	return $true
}

function forcerestart-service{
	write-host "Forcing service restart"
	$tosiserv = get-service "tosi*"
	restart-service $tosiserv.name -v
	return $?
}

function forcerestart-network{
	write-host "Forcing network restart"
	$tosidevs = get-pnpdevice -friendlyname "Tosibox*"
	foreach($device in $tosidevs){
		enable-pnpdevice -instanceid $device.instanceid -confirm:$false -v
	}
	return $?
}


function update-pwrsetting{
	write-host "Updating USB power policy settings"
	Set-CimInstance -Query 'SELECT * FROM MSPower_DeviceEnable WHERE InstanceName LIKE "USB\\%"' -Namespace root/WMI -Property @{Enable = $false}
	if($?){
		write-host "Success." -foregroundcolor Green
		return $true
	}
	else{
		write-host "Failed." -foregroundcolor Red
		return $false
	}
}

function powercycle-usb{
	$tosi_instanceid
	$usbdevs = get-pnpdevice -class USB | where-object {$_.HardwareID} | select-object Name, HardwareId, InstanceID
	foreach($device in $usbdevs){
		foreach($hwid in $device.HardwareId){
			if($hwid -eq $hwid1 -or $hwid -eq $hwid2){
				$tosi_instanceid = $device.InstanceID
			}
		}
	}
	Disable-PnpDevice -Instanceid $tosi_instanceid -Confirm:$false -v
	Start-Sleep -Seconds 10
	Enable-PnpDevice -InstanceId $tosi_instanceid -Confirm:$false -v
}

# MAIN
write-host "SYSTEM - INITIAL CHECK"
$servicestatus = check-service
$networkstatus = check-network
write-host "SYSTEM - SERVICE RUNNING: $servicestatus"
write-host "SYSTEM - NETWORK RUNNING: $networkstatus"
if(!$networkstatus){
	$startsuccess = forcerestart-network
	write-host "SYSTEM - NETWORK RESTARTED: $startsuccess"
}
if(!$servicestatus){
	$restartsuccess = forcerestart-service
	write-host "SYSTEM - SERVICE RESTARTED: $restartsuccess"
}
if(check-usb){
	powercycle-usb
	update-pwrsetting
}
else{
	write-host "SYSTEM -!!! CRITICAL: TOSIUSB NOT FOUND, CANNOT POWERCYCLE !!!" -foregroundcolor Red
}
write-host "SYSTEM - FINAL CHECK"
$usbstatus = check-usb
$servicestatus = check-service
$networkstatus = check-network
write-host "SYSTEM - USB RUNNING: $usbstatus"
write-host "SYSTEM - SERVICE RUNNING: $servicestatus"
write-host "SYSTEM - NETWORK RUNNING: $networkstatus"
Stop-Transcript # end logging
