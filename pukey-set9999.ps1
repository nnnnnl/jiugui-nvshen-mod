#requires -Version 5.1
<#
  酒鬼女神的酒诡 —— 上限改成 9999（界面能显示的最大值）
  ------------------------------------------------------------
  用法：双击「一键设为9999.bat」
  原理：见同目录 README.md
  说明：只改内存，不改游戏文件；重启游戏即恢复。
#>

$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class PkMem
{
    [DllImport("kernel32.dll", SetLastError=true)] public static extern IntPtr OpenProcess(uint a, bool i, int pid);
    [DllImport("kernel32.dll", SetLastError=true)] public static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll", SetLastError=true)] public static extern bool ReadProcessMemory(IntPtr h, IntPtr a, byte[] b, int n, out IntPtr r);
    [DllImport("kernel32.dll", SetLastError=true)] public static extern bool WriteProcessMemory(IntPtr h, IntPtr a, byte[] b, int n, out IntPtr w);
    [DllImport("kernel32.dll", SetLastError=true)] public static extern bool VirtualProtectEx(IntPtr h, IntPtr a, IntPtr n, uint np, out uint op);
    [DllImport("kernel32.dll", SetLastError=true)] public static extern IntPtr VirtualQueryEx(IntPtr h, IntPtr a, out MEMORY_BASIC_INFORMATION m, IntPtr l);

    [StructLayout(LayoutKind.Sequential)]
    public struct MEMORY_BASIC_INFORMATION { public IntPtr BaseAddress, AllocationBase; public uint AllocationProtect; public IntPtr RegionSize; public uint State, Protect, Type; }

    const uint PROCESS_VM_READ=0x0010, PROCESS_VM_WRITE=0x0020, PROCESS_VM_OPERATION=0x0008, PROCESS_QUERY_INFORMATION=0x0400;
    const uint MEM_COMMIT=0x1000, MEM_PRIVATE=0x20000, PAGE_NOACCESS=0x01, PAGE_GUARD=0x100, PAGE_READWRITE=0x04;

    public static IntPtr Open(int pid){ return OpenProcess(PROCESS_VM_READ|PROCESS_VM_WRITE|PROCESS_VM_OPERATION|PROCESS_QUERY_INFORMATION, false, pid); }

    public static int ReadInt(IntPtr h, long a){ byte[] b=new byte[4]; IntPtr g; if(!ReadProcessMemory(h,(IntPtr)a,b,4,out g)||(long)g!=4) return int.MinValue; return BitConverter.ToInt32(b,0); }
    public static long ReadPtr(IntPtr h, long a){ byte[] b=new byte[8]; IntPtr g; if(!ReadProcessMemory(h,(IntPtr)a,b,8,out g)||(long)g!=8) return -1; return BitConverter.ToInt64(b,0); }
    public static bool WriteInt(IntPtr h, long a, int v){ uint o; VirtualProtectEx(h,(IntPtr)a,(IntPtr)4,PAGE_READWRITE,out o); byte[] b=BitConverter.GetBytes(v); IntPtr w; return WriteProcessMemory(h,(IntPtr)a,b,4,out w)&&(long)w==4; }

    // 收集私有内存中 int32 落在 [lo, hi] 区间的所有地址
    public static List<long> CollectIntRange(IntPtr h, int lo, int hi)
    {
        var hits=new List<long>();
        long addr=0, max=0x7FFFFFFFFFFF;
        var mbi=new MEMORY_BASIC_INFORMATION(); int sz=Marshal.SizeOf(typeof(MEMORY_BASIC_INFORMATION));
        byte[] buf=new byte[4*1024*1024];
        while(addr<max)
        {
            if(VirtualQueryEx(h,(IntPtr)addr,out mbi,(IntPtr)sz)==IntPtr.Zero) break;
            long b=(long)mbi.BaseAddress, s=(long)mbi.RegionSize;
            if(s<=0) break;
            bool ok = mbi.State==MEM_COMMIT && mbi.Type==MEM_PRIVATE && (mbi.Protect&PAGE_NOACCESS)==0 && (mbi.Protect&PAGE_GUARD)==0;
            if(ok && s>=4)
            {
                long pos=0;
                while(pos<s)
                {
                    int n=(int)Math.Min((long)buf.Length, s-pos); n=(n/4)*4;
                    if(n<=0) break;
                    IntPtr got;
                    if(!ReadProcessMemory(h,(IntPtr)(b+pos),buf,n,out got)||(long)got<4){ pos+=n; continue; }
                    int cnt=(int)((long)got/4);
                    for(int k=0;k<cnt;k++){
                        int v=BitConverter.ToInt32(buf,k*4);
                        if(v>=lo && v<=hi) hits.Add(b+pos+k*4);
                    }
                    pos+=(long)cnt*4;
                }
            }
            addr=b+s; if(addr<0) break;
        }
        return hits;
    }

    // 收集私有内存中 int32 == val 的所有地址
    public static List<long> CollectInt(IntPtr h, int val)
    {
        var hits=new List<long>();
        long addr=0, max=0x7FFFFFFFFFFF;
        var mbi=new MEMORY_BASIC_INFORMATION(); int sz=Marshal.SizeOf(typeof(MEMORY_BASIC_INFORMATION));
        byte[] buf=new byte[4*1024*1024];
        while(addr<max)
        {
            if(VirtualQueryEx(h,(IntPtr)addr,out mbi,(IntPtr)sz)==IntPtr.Zero) break;
            long b=(long)mbi.BaseAddress, s=(long)mbi.RegionSize;
            if(s<=0) break;
            bool ok = mbi.State==MEM_COMMIT && mbi.Type==MEM_PRIVATE && (mbi.Protect&PAGE_NOACCESS)==0 && (mbi.Protect&PAGE_GUARD)==0;
            if(ok && s>=4)
            {
                long pos=0;
                while(pos<s)
                {
                    int n=(int)Math.Min((long)buf.Length, s-pos); n=(n/4)*4;
                    if(n<=0) break;
                    IntPtr got;
                    if(!ReadProcessMemory(h,(IntPtr)(b+pos),buf,n,out got)||(long)got<4){ pos+=n; continue; }
                    int cnt=(int)((long)got/4);
                    for(int k=0;k<cnt;k++){ if(BitConverter.ToInt32(buf,k*4)==val) hits.Add(b+pos+k*4); }
                    pos+=(long)cnt*4;
                }
            }
            addr=b+s; if(addr<0) break;
        }
        return hits;
    }
}
'@

function Write-Title($t){
  Write-Host ''
  Write-Host ('=' * 56) -ForegroundColor DarkCyan
  Write-Host (' ' + $t) -ForegroundColor Cyan
  Write-Host ('=' * 56) -ForegroundColor DarkCyan
}
function Write-Step($n,$t){ Write-Host ("  [{0}] {1}" -f $n,$t) -ForegroundColor White }
function Write-Ok($t){ Write-Host ("      OK  {0}" -f $t) -ForegroundColor Green }
function Write-Warn2($t){ Write-Host ("      !!  {0}" -f $t) -ForegroundColor Yellow }
function Write-Err($t){ Write-Host ("      错误: {0}" -f $t) -ForegroundColor Red }

Write-Title '酒鬼女神的酒诡 —— 上限设为 9999'

# ---------- 1. 找游戏 ----------
Write-Step 1 '查找游戏进程'
$proc = Get-Process | Where-Object {
    $_.ProcessName -like '*PUKEY*' -and $_.ProcessName -like '*Shipping*'
} | Select-Object -First 1

if(-not $proc){
    Write-Err '没有找到游戏进程'
    Write-Host ''
    Write-Host '  请先启动游戏（进到有 FEM / YOU 数字的对局界面），再运行本工具。' -ForegroundColor Yellow
    Read-Host '按回车退出'
    exit 1
}
Write-Ok ("{0}  (PID {1})" -f $proc.ProcessName, $proc.Id)

$h = [PkMem]::Open($proc.Id)
if($h -eq [IntPtr]::Zero){
    Write-Err '无法打开游戏进程（权限不足）'
    Write-Host '  请右键「一键设为9999.bat」→ 以管理员身份运行' -ForegroundColor Yellow
    Read-Host '按回车退出'
    exit 1
}

# ---------- 2. 输入当前上限 ----------
Write-Step 2 '输入当前屏幕上的「小字」（上限）数值'
Write-Host '      例如屏幕小字显示 36，就输入 36' -ForegroundColor DarkGray
Write-Host '      （必须 > 0；如果显示 0，说明还没进对局或刚开局，等一下再跑）' -ForegroundColor DarkGray
$cap = 0
while($true){
    $s = Read-Host '      当前小字 ='
    if([int]::TryParse($s, [ref]$cap) -and $cap -ge 1){ break }
    Write-Warn2 '请输入一个大于 0 的整数（比如 36）'
}

# ---------- 3. 定位对象 ----------
Write-Step 3 '扫描内存，定位玩家对象'
# 容差 ±5：因为脚本自己可能把内存改成 10002，而界面仍显示 9999
$tol = 5
$hits = [PkMem]::CollectIntRange($h, $cap - $tol, $cap + $tol)
Write-Host ("      内存中落在 {0}~{1} 的位置: {2} 个" -f ($cap-$tol),($cap+$tol),$hits.Count) -ForegroundColor DarkGray

# 取游戏主模块地址范围（用于校验虚表指针）
$exeMod = $proc.Modules | Where-Object { $_.ModuleName -like '*Shipping*' } | Select-Object -First 1
if(-not $exeMod){
    Write-Err '无法读取游戏模块信息'
    Read-Host '按回车退出'
    exit 1
}
$exeBase = $exeMod.BaseAddress.ToInt64()
$exeEnd  = $exeBase + $exeMod.ModuleMemorySize
Write-Host ("      游戏模块范围: 0x{0:X} ~ 0x{1:X}" -f $exeBase,$exeEnd) -ForegroundColor DarkGray

$cands = New-Object System.Collections.ArrayList
$candsLoose = New-Object System.Collections.ArrayList
foreach($a in $hits){
    $x = [long]$a - 0x1E8
    if($x -lt 0x1000){ continue }
    # 硬性条件0（最强）：对象开头必须是虚表指针，且落在游戏模块内
    $vt = [PkMem]::ReadPtr($h, $x)
    if($vt -lt $exeBase -or $vt -ge $exeEnd){ continue }
    $p = [PkMem]::ReadPtr($h, $x + 0x2D0)
    if($p -le 0x100000000 -or $p -ge 0x7FFFFFFFFFFF){ continue }
    $mx = [PkMem]::ReadInt($h, $p + 0xD8)
    if($mx -lt 1 -or $mx -gt 100000000){ continue }
    # 硬性条件2：基础值是合理小整数
    $base = [PkMem]::ReadInt($h, $x + 0x23C)
    if($base -lt 0 -or $base -gt 2000){ continue }
    $delta = [PkMem]::ReadInt($h, $x + 0x240)
    if($delta -lt -100000 -or $delta -gt 100000){ continue }
    # 硬性条件3：配置对象 +0xD0 / +0xD4 是合理小整数
    $c1 = [PkMem]::ReadInt($h, $p + 0xD0)
    $c2 = [PkMem]::ReadInt($h, $p + 0xD4)
    if($c1 -lt 0 -or $c1 -gt 100000){ continue }
    if($c2 -lt 0 -or $c2 -gt 100000){ continue }
    $actCap = [PkMem]::ReadInt($h, [long]$a)
    $obj = [PSCustomObject]@{ X=$x; P=$p; Max=$mx; Base=$base; Delta=$delta; ActCap=$actCap; CapAddr=[long]$a }
    # 硬性条件1：配置最大值必须 >= 实际上限
    if($mx -lt $actCap){ [void]$candsLoose.Add($obj); continue }
    [void]$cands.Add($obj)
}

# 兼容场景：界面数字还没刷新（刚用过道具/刚升级），导致"最大值 < 界面值"
if($cands.Count -eq 0 -and $candsLoose.Count -gt 0){
    $cands = $candsLoose
    Write-Warn2 '注意：放宽了"配置最大值≥上限"的校验（可能是界面数值未同步）'
}

if($cands.Count -eq 0){
    Write-Err '没有定位到玩家对象'
    Write-Host '  请依次确认：' -ForegroundColor Yellow
    Write-Host '    ① 游戏处于对局中（能看到 FEM/YOU 数字，不是大厅）' -ForegroundColor Yellow
    Write-Host '    ② 输入的小字数值和屏幕显示完全一致' -ForegroundColor Yellow
    Write-Host '    ③ 如果刚用过改上限的道具，界面可能没刷新，建议重开一局再跑' -ForegroundColor Yellow
    Read-Host '按回车退出'
    exit 1
}

# 排序：优先"配置最大值==99"（原始状态），其次最大值更大的（更可能是同一个对象）
$ranked = $cands | Sort-Object `
    @{Expression={ if($_.Max -eq 99){0}else{1} }}, `
    @{Expression={ -$_.Max }}
$target = $ranked | Select-Object -First 1

if($cands.Count -gt 1){
    Write-Warn2 ("有 {0} 个候选，已按可信度排序（取第 1 个）：" -f $cands.Count)
    $ranked | Select-Object -First 3 | ForEach-Object {
        Write-Host ("        对象=0x{0:X}  配置最大值={1}  增量={2}" -f $_.X,$_.Max,$_.Delta) -ForegroundColor DarkGray
    }
}
if($cands.Count -gt 8){
    Write-Warn2 '候选偏多，可能输入的数字太常见。若结果不对，建议升级后再跑一次'
}

Write-Ok ("找到 {0} 个候选，采用: 对象=0x{1:X}  上限地址=0x{2:X}" -f $cands.Count, $target.X, $target.CapAddr)
Write-Host ("      实际内存上限={0}（屏幕={1}）  基础={2}  增量={3}  配置最大值={4}" -f $target.ActCap,$cap,$target.Base,$target.Delta,$target.Max) -ForegroundColor DarkGray

# ---------- 4. 计算并写入 ----------
Write-Step 4 '解除 99 限制，布置到 9999'
# 注意：PowerShell 变量不区分大小写，这里不能复用 $target 这个名字
$goalValue = 9999
if($target.P -le 0x1000 -or $target.X -le 0x1000){
    Write-Err '内部校验失败：对象地址异常，已中止（未写入任何数据）'
    Read-Host '按回车退出'
    exit 1
}
$bonus  = $target.ActCap - ($target.Base + $target.Delta)   # 其他加成（固定值）
$newDelta = $goalValue + 3 - $target.Base - $bonus   # 用一次 -3 道具后应得到 9999
$newCap   = $goalValue + 3                           # 另一条路径：直接减 3

Write-Host ("      推算: 其他加成={0}  目标增量={1}  目标上限={2}" -f $bonus,$newDelta,$newCap) -ForegroundColor DarkGray

[void][PkMem]::WriteInt($h, $target.P + 0xD8, 1000000)   # 解除最大值为 99 的限制
[void][PkMem]::WriteInt($h, $target.X + 0x240, $newDelta)
[void][PkMem]::WriteInt($h, $target.X + 0x1E8, $newCap)

Start-Sleep -Milliseconds 300
$chkMax = [PkMem]::ReadInt($h, $target.P + 0xD8)
$chkCap = [PkMem]::ReadInt($h, $target.X + 0x1E8)
$chkDelta = [PkMem]::ReadInt($h, $target.X + 0x240)
if($chkMax -eq 1000000 -and $chkCap -eq $newCap -and $chkDelta -eq $newDelta){
    Write-Ok ("写入完成并校验通过: 最大值={0}  上限={1}  增量={2}" -f $chkMax,$chkCap,$chkDelta)
} else {
    Write-Err ("写入后校验失败: 最大值={0}  上限={1}  增量={2}" -f $chkMax,$chkCap,$chkDelta)
    Write-Host '  可能游戏已重开对局，请重新运行本工具' -ForegroundColor Yellow
    Read-Host '按回车退出'
    exit 1
}

[void][PkMem]::CloseHandle($h)

# ---------- 5. 告诉用户下一步 ----------
Write-Title '下一步：回游戏用一次「上限 -3」道具'
Write-Host ''
Write-Host '  为什么还要用道具？' -ForegroundColor Yellow
Write-Host '  因为界面只在"游戏自己改变上限"时才刷新。' -ForegroundColor Gray
Write-Host '  你手动改内存，界面是不会理的。' -ForegroundColor Gray
Write-Host ''
Write-Host '  用完道具后，YOU 的小字应该变成  9,999' -ForegroundColor Green
Write-Host ''
Write-Host '  注意：' -ForegroundColor Yellow
Write-Host '   · 不要重开游戏/重开对局，否则地址失效要重跑' -ForegroundColor Gray
Write-Host '   · 上限再往下用道具会继续减少（9996、9993…）' -ForegroundColor Gray
Write-Host '   · 超过 9999 界面就会裁切（文本框只有约 5 个字符宽）' -ForegroundColor Gray
Write-Host ''
Read-Host '按回车退出'
