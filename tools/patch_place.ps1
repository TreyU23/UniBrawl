# Syncs every script in src/ into UniBrawl.rbxlx WITHOUT Rojo.
# (If you have Rojo, prefer:  rojo build default.project.json -o UniBrawl.rbxlx )
#
#   powershell -ExecutionPolicy Bypass -File tools/patch_place.ps1          sync the place file
#   powershell -ExecutionPolicy Bypass -File tools/patch_place.ps1 -Check   write nothing, list the differences
#   ... -Root <folder>                                                      use another copy of the project
#
# The folders come from default.project.json and the file names follow Rojo:
#   X.luau = ModuleScript X,  X.server.luau = Script X,  X.client.luau = LocalScript X
# Existing scripts get their Source replaced, missing ones are added to the right parent, and nothing else
# in the file changes. A script that is in the place but not in src is reported, never deleted.
#
# Safe to re-run. Aborts without writing if anything is unexpected. Close the place in Studio first.
# Exit codes: 0 = in sync / synced, 1 = -Check found differences, 2 = aborted, nothing written.
# A mistyped parameter also exits 1, with PowerShell's own error message.
# (Scripts that exist only in the place do not count as a difference: a sync would not remove them.)
[CmdletBinding()]
param(
    [string]$Root,
    [switch]$Check
)
Set-StrictMode -Version 2
$ErrorActionPreference = 'Stop'

# no BOM when writing, throw on invalid bytes when reading
$enc = New-Object System.Text.UTF8Encoding($false, $true)
$ordinal = [StringComparison]::Ordinal
$scriptClasses = 'Script', 'LocalScript', 'ModuleScript'

# Newlines do not count as a difference: XML readers turn CRLF into LF anyway.
function ConvertTo-Lf([string]$s) { return $s.Replace("`r`n", "`n").Replace("`r", "`n") }

# ------------------------------------------------------------------------------------------- src side

# One entry per script file: the container it belongs to (a path of name/class steps), name, class, source.
function Read-SourceTree([string]$root) {
    $projectFile = Join-Path $root 'default.project.json'
    $project = [IO.File]::ReadAllText($projectFile, $enc) | ConvertFrom-Json
    $list = New-Object System.Collections.Generic.List[object]
    Add-ProjectNode $root $project.tree @() $list
    if ($list.Count -eq 0) { throw "no scripts found through $projectFile" }
    return , $list
}

function Add-ProjectNode([string]$root, $node, [object[]]$steps, $list) {
    $pathProp = $node.PSObject.Properties['$path']
    if ($null -ne $pathProp) {
        if ($pathProp.Value -isnot [string]) { throw 'unsupported $path in default.project.json' }
        Add-SourceFolder $root $pathProp.Value $steps $list
    }
    foreach ($prop in $node.PSObject.Properties) {
        if ($prop.Name.StartsWith('$')) { continue }
        $classProp = $prop.Value.PSObject.Properties['$className']
        $class = if ($null -ne $classProp) { $classProp.Value } else { 'Folder' }
        Add-ProjectNode $root $prop.Value ($steps + @([pscustomobject]@{ Name = $prop.Name; Class = $class })) $list
    }
}

function Add-SourceFolder([string]$root, [string]$rel, [object[]]$steps, $list) {
    $dir = Join-Path $root $rel
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) { throw "source folder $rel not found" }
    $seen = New-Object System.Collections.Generic.HashSet[string]
    foreach ($entry in Get-ChildItem -LiteralPath $dir | Sort-Object Name) {
        $label = "$rel/$($entry.Name)"
        if ($entry.PSIsContainer) { throw "$label is a sub-folder, which this script does not support (use Rojo)" }
        $m = [regex]::Match($entry.Name, '^(?<name>.+?)(?<kind>\.server|\.client)?\.luau$')
        if (-not $m.Success) { throw "$label is not a .luau file" }
        $name = $m.Groups['name'].Value
        if ($name -ceq 'init') { throw "$label turns its folder into a script in Rojo, which this script does not support" }
        if (-not $seen.Add($name)) { throw "two files in $rel are both named '$name' in Roblox" }
        $class = switch ($m.Groups['kind'].Value) { '.server' { 'Script' } '.client' { 'LocalScript' } default { 'ModuleScript' } }

        $source = ConvertTo-Lf ([IO.File]::ReadAllText($entry.FullName, $enc))
        if ($source.Contains(']]>')) { throw "$label contains ']]>', which cannot be embedded (put a space before the '>')" }
        if ($source -cmatch '[\x00-\x08\x0B\x0C\x0E-\x1F￾￿]') { throw "$label contains a control character that XML does not allow" }
        $list.Add([pscustomobject]@{ Steps = $steps; Name = $name; Class = $class; Source = $source; File = $label })
    }
}

# ----------------------------------------------------------------------------------------- place side

# Parses the place text. XmlDocument supplies the meaning (class, name, source); a small scanner supplies the
# character offsets needed to edit the text in place. The two must agree on every item.
function Read-Place([string]$text) {
    $doc = New-Object System.Xml.XmlDocument
    $doc.XmlResolver = $null
    $doc.PreserveWhitespace = $true
    $doc.LoadXml($text)
    if ($null -ne $doc.DocumentType -or $doc.DocumentElement.Name -cne 'roblox') { throw 'not a Roblox XML place' }

    $items = New-Object System.Collections.Generic.List[object]
    $stack = New-Object System.Collections.Generic.Stack[object]
    $token = '(?s)<!\[CDATA\[.*?\]\]>|<!--.*?-->|<\?.*?\?>|' +
        '<(?<close>/?)(?<tag>[A-Za-z_][\w.:-]*)(?<attrs>(?:[^<>"'']|"[^"]*"|''[^'']*'')*?)(?<self>/?)>'
    foreach ($m in [regex]::Matches($text, $token)) {
        $tag = $m.Groups['tag'].Value
        if ($tag -ceq '') { continue } # CDATA, comment, <?xml ?>
        $end = $m.Index + $m.Length
        if ($m.Groups['close'].Value -cne '/') {
            $parent = if ($stack.Count -gt 0) { $stack.Peek() } else { $null }
            $frame = [pscustomobject]@{ Tag = $tag; Item = $null; Owner = $null; IsSource = $false; Parent = $parent }
            if ($tag -ceq 'Item') {
                $up = $parent
                while ($null -ne $up -and $null -eq $up.Item) { $up = $up.Parent }
                $frame.Item = [pscustomobject]@{
                    Class = ''; Referent = ''; Name = ''; Source = $null
                    Parent = $(if ($null -ne $up) { $up.Item } else { $null })
                    Children = New-Object System.Collections.Generic.List[object]
                    Start = $m.Index; LastChildEnd = -1; SourceStart = -1; SourceEnd = -1; SourceTag = ''
                }
                $items.Add($frame.Item)
                if ($null -ne $frame.Item.Parent) { $frame.Item.Parent.Children.Add($frame.Item) }
            }
            elseif ($tag -ceq 'Properties' -and $null -ne $parent -and $null -ne $parent.Item) {
                $frame.Owner = $parent.Item
            }
            elseif ($null -ne $parent -and $null -ne $parent.Owner -and $m.Groups['attrs'].Value -cmatch '\bname\s*=\s*["'']Source["'']') {
                $frame.IsSource = $true
                if ($m.Groups['self'].Value -cne '/') {
                    $parent.Owner.SourceStart = $end
                    $parent.Owner.SourceTag = $tag
                }
            }
            if ($m.Groups['self'].Value -cne '/') { $stack.Push($frame); continue }
        }
        else {
            if ($stack.Count -eq 0) { throw "unexpected </$tag>" }
            $frame = $stack.Pop()
            if ($frame.Tag -cne $tag) { throw "expected </$($frame.Tag)>, found </$tag>" }
            if ($frame.IsSource) { $frame.Parent.Owner.SourceEnd = $m.Index }
        }
        # an element just ended: remember where, for its parent item
        if ($null -ne $frame.Parent -and $null -ne $frame.Parent.Item) { $frame.Parent.Item.LastChildEnd = $end }
    }
    if ($stack.Count -ne 0) { throw 'unclosed element' }

    $nodes = $doc.SelectNodes('//Item')
    if ($nodes.Count -ne $items.Count) { throw "item count mismatch ($($nodes.Count) / $($items.Count))" }
    $refs = New-Object System.Collections.Generic.HashSet[string]
    for ($i = 0; $i -lt $items.Count; $i++) {
        $node = $nodes[$i]
        $item = $items[$i]
        $item.Class = $node.GetAttribute('class')
        $item.Referent = $node.GetAttribute('referent')
        if ($item.Referent -ceq '' -or -not $refs.Add($item.Referent)) { throw "missing or duplicate referent '$($item.Referent)'" }
        # cross-check the scanner: same start tag, same parent
        $tagText = $text.Substring($item.Start, $text.IndexOf('>', $item.Start) + 1 - $item.Start)
        if (-not $tagText.Contains('"' + $item.Class + '"') -or -not $tagText.Contains('"' + $item.Referent + '"')) {
            throw "scanner and XML parser disagree at item $($item.Referent)"
        }
        $parentRef = if ($null -ne $item.Parent) { $item.Parent.Referent } else { '' }
        $nodeParentRef = if ($node.ParentNode.Name -ceq 'Item') { $node.ParentNode.GetAttribute('referent') } else { '' }
        if ($parentRef -cne $nodeParentRef) { throw "scanner and XML parser disagree about the parent of item $($item.Referent)" }

        $nameNode = $node.SelectSingleNode('Properties/string[@name="Name"]')
        $item.Name = if ($null -ne $nameNode) { $nameNode.InnerText } else { $item.Class }
        if ($scriptClasses -ccontains $item.Class) {
            $sourceNodes = $node.SelectNodes('Properties/*[@name="Source"]')
            if ($sourceNodes.Count -ne 1 -or $item.SourceStart -lt 0 -or $item.SourceEnd -lt $item.SourceStart) {
                throw "$(Get-ItemPath $item) has no editable Source"
            }
            $item.Source = ConvertTo-Lf $sourceNodes[0].InnerText
        }
    }
    return , $items
}

function Get-ItemPath($item) {
    $names = @()
    while ($null -ne $item) { $names = @($item.Name) + $names; $item = $item.Parent }
    return $names -join '/'
}

function Find-Container($items, [object[]]$steps) {
    $candidates = @($items | Where-Object { $null -eq $_.Parent })
    $found = $null
    $path = ''
    foreach ($step in $steps) {
        $path += '/' + $step.Name
        $hits = @($candidates | Where-Object { $_.Name -ceq $step.Name })
        if ($hits.Count -ne 1) { throw "expected exactly one '$path' in the place, found $($hits.Count)" }
        $found = $hits[0]
        if ($found.Class -cne $step.Class) { throw "'$path' is a $($found.Class) in the place, expected $($step.Class)" }
        $candidates = $found.Children.ToArray() # @() on a generic List fails in Windows PowerShell
    }
    if ($null -eq $found) { throw 'scripts directly under the DataModel are not supported' }
    return $found
}

# Pairs every source file with its container and its existing item ($null when it has to be added).
function Join-Scripts($sources, $items) {
    foreach ($src in $sources) {
        $container = Find-Container $items $src.Steps
        $path = "$(Get-ItemPath $container)/$($src.Name)"
        $hits = @($container.Children | Where-Object { $_.Name -ceq $src.Name })
        if ($hits.Count -gt 1) { throw "'$path' exists $($hits.Count) times in the place" }
        $item = if ($hits.Count -eq 1) { $hits[0] } else { $null }
        if ($null -ne $item -and $item.Class -cne $src.Class) {
            throw "'$path' is a $($item.Class) in the place but $($src.File) makes a $($src.Class)"
        }
        [pscustomobject]@{
            Src = $src; Container = $container; Item = $item; Path = $path
            Same = ($null -ne $item -and [string]::Equals($item.Source, $src.Source, $ordinal))
        }
    }
}

# Same shape as the items Rojo wrote: 2-space steps, RunContext on Script only.
function Format-ScriptItem($src, [string]$referent, [string]$indent, [string]$unit, [string]$sourceTag, [string]$nl) {
    $in1 = $indent + $unit
    $in2 = $in1 + $unit
    $lines = @(
        "$indent<Item class=`"$($src.Class)`" referent=`"$referent`">"
        "$in1<Properties>"
        "$in2<string name=`"Name`">$([Security.SecurityElement]::Escape($src.Name))</string>"
        if ($src.Class -ceq 'Script') { "$in2<token name=`"RunContext`">0</token>" }
        "$in2<$sourceTag name=`"Source`"><![CDATA[$($src.Source.Replace("`n", $nl))]]></$sourceTag>"
        "$in1</Properties>"
        "$indent</Item>"
    )
    return $lines -join $nl
}

# ---------------------------------------------------------------------------------------------- main

function Invoke-Sync([string]$root, [bool]$checkOnly) {
    $place = Join-Path $root 'UniBrawl.rbxlx'
    $text = [IO.File]::ReadAllText($place, $enc)
    $hasCrlf = $text.Contains("`r`n")
    if ($hasCrlf -and $text -cmatch '(?<!\r)\n') { throw 'the place file mixes CRLF and LF line endings' }
    $nl = if ($hasCrlf) { "`r`n" } else { "`n" }

    $sources = Read-SourceTree $root
    $items = Read-Place $text
    $pairs = @(Join-Scripts $sources $items)
    $changed = @($pairs | Where-Object { $null -ne $_.Item -and -not $_.Same })
    $missing = @($pairs | Where-Object { $null -eq $_.Item })
    $known = New-Object System.Collections.Generic.HashSet[string]
    foreach ($p in $pairs) { if ($null -ne $p.Item) { [void]$known.Add($p.Item.Referent) } }
    $extra = @($items | Where-Object { $scriptClasses -ccontains $_.Class -and -not $known.Contains($_.Referent) })

    $verbs = if ($checkOnly) { 'differs', 'missing' } else { 'updated', 'added' }
    $report = @()
    foreach ($p in $changed) { $report += "  $($verbs[0])  $($p.Path)  ($($p.Src.File))" }
    foreach ($p in $missing) { $report += "  $($verbs[1])  $($p.Path)  ($($p.Src.File), $($p.Src.Class))" }
    foreach ($e in $extra) { $report += "  only in the place, not in src (left alone)  $(Get-ItemPath $e)  ($($e.Class))" }
    $same = @($pairs | Where-Object { $_.Same }).Count
    $different = $changed.Count + $missing.Count

    if ($checkOnly -or $different -eq 0) {
        $report
        "$place : $same of $($pairs.Count) scripts match src, $($changed.Count) differ, $($missing.Count) missing, $($extra.Count) only in the place. Nothing written."
        $script:exitCode = if ($different -gt 0) { 1 } else { 0 }
        return
    }

    # --- build the edits (offsets into the original text)
    $edits = @()
    foreach ($p in $changed) {
        $edits += [pscustomobject]@{
            Start = $p.Item.SourceStart; End = $p.Item.SourceEnd
            Text = '<![CDATA[' + $p.Src.Source.Replace("`n", $nl) + ']]>'
        }
    }
    $used = New-Object System.Collections.Generic.HashSet[string]
    foreach ($i in $items) { [void]$used.Add($i.Referent) }
    $next = 9001 # hand-added items are numbered from here, well clear of Rojo's 0, 1, 2...
    $sourceTag = 'string'
    foreach ($i in $items) { if ($i.SourceTag -cne '') { $sourceTag = $i.SourceTag; break } }
    foreach ($group in $missing | Group-Object { $_.Container.Referent }) {
        $container = $group.Group[0].Container
        if ($container.LastChildEnd -lt 0) { throw "'$(Get-ItemPath $container)' is empty in the place" }
        $lineStart = $text.LastIndexOf("`n", $container.Start) + 1
        $indent = $text.Substring($lineStart, $container.Start - $lineStart)
        if ($indent -cnotmatch '^[ \t]*$') { throw "'$(Get-ItemPath $container)' does not start on its own line" }
        $unit = if ($indent.Contains("`t")) { "`t" } else { '  ' }
        $insert = ''
        foreach ($p in $group.Group) {
            while (-not $used.Add([string]$next)) { $next++ }
            $insert += $nl + (Format-ScriptItem $p.Src ([string]$next) ($indent + $unit) $unit $sourceTag $nl)
        }
        $edits += [pscustomobject]@{ Start = $container.LastChildEnd; End = $container.LastChildEnd; Text = $insert }
    }

    # --- apply them, last one first so that earlier offsets stay valid
    $new = $text
    $limit = $text.Length
    foreach ($e in $edits | Sort-Object Start -Descending) {
        if ($e.End -gt $limit) { throw 'overlapping edits' }
        $new = $new.Substring(0, $e.Start) + $e.Text + $new.Substring($e.End)
        $limit = $e.Start
    }

    # --- verify the result before touching the file (Read-Place also rejects bad XML and duplicate referents)
    $newItems = Read-Place $new
    if ($newItems.Count -ne $items.Count + $missing.Count) { throw 'unexpected number of items after the edit' }
    foreach ($p in Join-Scripts $sources $newItems) { if (-not $p.Same) { throw "$($p.Path) did not come out right" } }
    $byRef = New-Object 'System.Collections.Generic.Dictionary[string,object]'
    foreach ($i in $newItems) { $byRef.Add($i.Referent, $i) }
    foreach ($old in $items) {
        $now = $null
        if (-not $byRef.TryGetValue($old.Referent, [ref]$now) -or $now.Class -cne $old.Class -or (Get-ItemPath $now) -cne (Get-ItemPath $old)) {
            throw "item $($old.Referent) ($(Get-ItemPath $old)) was disturbed"
        }
        if (-not $known.Contains($old.Referent) -and -not [string]::Equals([string]$now.Source, [string]$old.Source, $ordinal)) {
            throw "the source of $(Get-ItemPath $old) was disturbed"
        }
    }

    # --- write next to the place and swap, so a failed write cannot leave half a file
    if (-not [string]::Equals([IO.File]::ReadAllText($place, $enc), $text, $ordinal)) { throw 'the place file changed while this script was running' }
    $temp = "$place.tmp"
    try {
        [IO.File]::WriteAllText($temp, $new, $enc)
        [IO.File]::Replace($temp, $place, [NullString]::Value)
    }
    finally { if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force } }

    $report
    "$place : $($changed.Count) updated, $($missing.Count) added, $same already matched, $($extra.Count) only in the place."
    $script:exitCode = 0
}

$exitCode = 2
try {
    if (-not $Root) { $Root = Split-Path -Parent $PSScriptRoot }
    $Root = (Resolve-Path -LiteralPath $Root).ProviderPath
    Invoke-Sync $Root $Check.IsPresent
}
catch {
    [Console]::Error.WriteLine("ABORTED, nothing written: $($_.Exception.Message)")
    $exitCode = 2
}
exit $exitCode
