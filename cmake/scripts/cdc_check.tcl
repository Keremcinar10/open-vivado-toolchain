# cdc_check.tcl - clock domains, related-clock setup requirements and a structural CDC check.
# Runs in Yosys' built-in Tcl (no host Tcl/Python):
#   cmake -E env FPGA_CDC_JSON=<netlist.json> FPGA_CDC_TOP=<top> FPGA_CDC_OUT=<cdc.txt>
#                [FPGA_CDC_XDC=<translated.xdc>] yosys -q -c cdc_check.tcl
# Input: the flattened synth_xilinx netlist. Output: TAB-separated lines for report.cmake:
#   CLOCK <name> <net names, space-separated> <root> <period ns|-> <FF count>
#   REQ   <launch clock> <capture clock> <pos|neg> <pos|neg> <setup requirement ns>
#   CROSS <SYNC|LOGIC|UNSYNC|RELATED|PLLIO> <from clock> <to clock> <dest FF> <source FF> <note>
#   MULTI <from clock> <to clock> <number of separate 1-bit synchronizers>
#   NOTE  <text>
# Related clocks = same top-level port or same PLL/MMCM (periods from PLL/MMCM parameters and
# the XDC input period). Only FF->FF crossings (FD[RSCP]E, negedge FD*_1, FDCPE); BRAM, DSP,
# SRL and LUTRAM are not traversed. Delays are not used here: this part needs no timing data.

set top  $::env(FPGA_CDC_TOP)
set outf $::env(FPGA_CDC_OUT)
set xdcf ""
if {[info exists ::env(FPGA_CDC_XDC)]} { set xdcf $::env(FPGA_CDC_XDC) }
set lines {}
proc emit {args} {
  set f {}
  foreach a $args { lappend f [string map [list \t " " \n " " \r ""] $a] }
  lappend ::lines [join $f \t]
}

# --- Yosys helpers -----------------------------------------------------------------------
# Escape a name for a select pattern (*, ?, [ ] and \ are wildcard syntax there).
proc esc {s} { return [string map [list \\ \\\\ * \\* ? \\? \[ \\\[ \] \\\]] $s] }
# Objects of a selection expression, without the "module/" prefix.
proc sel {args} {
  set r [yosys tee -q -s result.string select -list {*}$args]
  set out {}
  foreach l [split $r \n] {
    set l [string trim $l]
    if {$l eq ""} continue
    set i [string first / $l]
    lappend out [string range $l [expr {$i + 1}] end]
  }
  return $out
}
proc wsel {names} {
  set p {}
  foreach n $names { lappend p "w:[esc $n]" }
  return $p
}
# Cell parameter: string form first (reals, strings), integer form for bit-vector params.
proc pget {cell name default} {
  if {[catch {rtlil::get_param -string $::top $cell $name} v]} { return $default }
  # Bit-vector params come back as raw bytes from -string: read those as integers.
  if {$v eq "" || ![regexp {^[[:print:]]*$} $v]} {
    if {[catch {rtlil::get_param -int $::top $cell $name} v]} { return $default }
  }
  return [string trim $v "\" "]
}

yosys read_json $::env(FPGA_CDC_JSON)
yosys hierarchy -top $top
# ASYNC_REG sits on the HDL register (a wire, possibly a bus); splitnets drops it -> remember
# the names first. Cells may carry it too (instantiated FDRE).
set async_names {}
foreach v {TRUE true True 1} {
  lappend async_names {*}[sel w:* a:ASYNC_REG=$v %i] {*}[sel c:* a:ASYNC_REG=$v %i]
}
# One wire per bit: select works on whole wires, and buses would merge unrelated bits.
yosys splitnets -ports

# Fabric FFs: posedge, negedge (_1) and FDCPE (async set + reset).
set fftypes {FDRE FDSE FDCE FDPE FDRE_1 FDSE_1 FDCE_1 FDPE_1 FDCPE}
set ffin {D CE R S CLR PRE}
set stoptypes {BUFG BUFGCTRL BUFGCE BUFGMUX BUFH BUFHCE BUFR BUFIO IBUF IBUFG IBUFDS IBUFGDS
  PLLE2_BASE PLLE2_ADV MMCME2_BASE MMCME2_ADV RAMB18E1 RAMB36E1 DSP48E1 SRL16E SRLC16E SRLC32E
  RAM32X1S RAM64X1S RAM128X1S RAM256X1S RAM32X1D RAM64X1D RAM128X1D RAM32M RAM64M}
# Walk rules: stop at FF inputs (backward) / FF outputs (forward) and at clocked or IO cells.
set rule_b "%ci*:-[join $fftypes ,]\[[join $ffin ,],C\]:-[join $stoptypes ,]"
set rule_f "%co*:-[join $fftypes ,]\[Q\]:-[join $stoptypes ,]"
set ffpat {}
foreach t $fftypes { lappend ffpat "t:$t" }
yosys select -set ffs {*}$ffpat

# Cell types of interest for the clock trace (select has no "type of" query).
set ctype [dict create]
foreach t {BUFG BUFGCTRL BUFGCE BUFGMUX BUFH BUFHCE BUFR BUFIO IBUF IBUFG IBUFDS IBUFGDS
           PLLE2_BASE PLLE2_ADV MMCME2_BASE MMCME2_ADV} {
  foreach c [sel t:$t] { dict set ctype $c $t }
}

# create_clock periods per port from the translated XDC ("create_clock -period P [get_ports N]").
set xperiod [dict create]
if {$xdcf ne "" && [file exists $xdcf]} {
  set fh [open $xdcf r]
  foreach l [split [read $fh] \n] {
    if {[regexp {^\s*create_clock\s.*-period\s+([0-9.]+).*\[get_ports\s+\{?\s*([^\]\}\s]+)} $l -> p n]} {
      dict set xperiod $n $p
    } elseif {[regexp {^\s*create_clock\s} $l]} {
      emit NOTE "clock period not understood (no period used): [string trim $l]"
    }
  }
  close $fh
}

# --- clock trace: FF clock net -> buffers -> root (PORT / PLL output / FABRIC / OTHER) ------
proc aliases {names} { return [lsort -unique [sel {*}[wsel $names] %a]] }
# Returns {names kind id port}: kind PORT (id = port name), PLL (id = cell, port = output),
# FABRIC (id = driving cell: gated or divided clock), OTHER (BUFR/BUFIO/undriven; id = why).
proc trace {names} {
  set all $names
  for {set hop 0} {$hop < 16} {incr hop} {
    set ports [sel {*}[wsel $names] x:* %i]
    set drv [sel {*}[wsel $names] %ci1 w:* %d]
    if {[llength $drv] == 0} {
      if {[llength $ports]} { return [list $all PORT [lindex $ports 0] ""] }
      return [list $all OTHER undriven ""]
    }
    set c [lindex $drv 0]
    if {![dict exists $::ctype $c]} { return [list $all FABRIC $c ""] }
    set t [dict get $::ctype $c]
    switch -glob -- $t {
      PLLE2_* - MMCME2_* {
        foreach p {CLKOUT0 CLKOUT1 CLKOUT2 CLKOUT3 CLKOUT4 CLKOUT5 CLKOUT6 CLKOUT0B CLKOUT1B
                   CLKOUT2B CLKOUT3B CLKFBOUT CLKFBOUTB} {
          set w [sel c:[esc $c] "%co:+\[$p\]" w:* %i %a]
          foreach n $names {
            if {[lsearch -exact $w $n] >= 0} { return [list $all PLL $c $p] }
          }
        }
        return [list $all OTHER "$c (unknown output)" ""]
      }
      BUFR - BUFIO { return [list $all OTHER "$t $c" ""] }
      BUFGCTRL - BUFGMUX { set inp I0 }
      default { set inp I }
    }
    set in [sel c:[esc $c] "%ci:+\[$inp\]" w:* %i]
    if {[llength $in] == 0} { return [list $all OTHER "$t $c (no input)" ""] }
    set names [aliases $in]
    lappend all {*}$names
  }
  return [list $all OTHER "buffer chain too long" ""]
}

# Period/offset/duty of a PLL/MMCM output (ns), or {} if the input period is unknown.
proc pll_clock {c port} {
  set t [dict get $::ctype $c]
  set tin ""
  set r [trace [sel c:[esc $c] {%ci:+[CLKIN1]} w:* %i]]
  if {[lindex $r 1] eq "PORT" && [dict exists $::xperiod [lindex $r 2]]} {
    set tin [dict get $::xperiod [lindex $r 2]]
  }
  if {$tin eq ""} { set tin [pget $c CLKIN1_PERIOD ""] }
  if {$tin eq "" || ![string is double -strict $tin] || $tin <= 0} { return {} }
  set d [pget $c DIVCLK_DIVIDE 1]
  if {[string match MMCM* $t]} {
    set m [pget $c CLKFBOUT_MULT_F 5]
  } else {
    set m [pget $c CLKFBOUT_MULT 5]
  }
  set inv [expr {[string index $port end] eq "B" ? 1 : 0}]
  set base [expr {$inv ? [string range $port 0 end-1] : $port}]
  if {$base eq "CLKFBOUT"} {
    set o $m
    set ph [pget $c CLKFBOUT_PHASE 0]
    set duty 0.5
  } else {
    if {[string match MMCM* $t] && $base eq "CLKOUT0"} {
      set o [pget $c CLKOUT0_DIVIDE_F 1]
    } else {
      set o [pget $c ${base}_DIVIDE 1]
    }
    set ph [pget $c ${base}_PHASE 0]
    set duty [pget $c ${base}_DUTY_CYCLE 0.5]
  }
  set per [expr {double($tin) * $d * $o / $m}]
  set off [expr {fmod(double($ph) / 360.0 * $per + ($inv ? $per / 2.0 : 0.0), $per)}]
  if {$off < 0} { set off [expr {$off + $per}] }
  # Units for the edge search: O in 1/8 steps (MMCM fractional divide) -> integer multiples.
  return [list $per $off $duty [expr {round(double($o) * 8)}] [list $tin $d $m]]
}

# --- clock domains ---------------------------------------------------------------------
set doms {}
set seen {}
foreach w [sel @ffs {%ci:+[C]} w:* %i] {
  if {[lsearch -exact $seen $w] >= 0} continue
  set al [aliases [list $w]]
  lappend seen {*}$al
  lappend doms $al
}
set dinfo {}
set i 0
foreach al $doms {
  yosys select -set cw$i {*}[wsel $al]
  yosys select -set d$i @cw$i {%co:+[C]} @ffs %i
  set nff [llength [sel @d$i]]
  set r [trace $al]
  set names [lsort -unique [lindex $r 0]]
  # Display name: first public net name from the FF side up.
  set disp [lindex $al 0]
  foreach n [lindex $r 0] {
    if {![string match {$*} $n]} { set disp $n; break }
  }
  set kind [lindex $r 1]
  set id [lindex $r 2]
  set port [lindex $r 3]
  set per ""; set off 0.0; set duty 0.5; set unit 1; set pllin ""
  if {$kind eq "PORT" && [dict exists $xperiod $id]} {
    set per [dict get $xperiod $id]
  } elseif {$kind eq "PLL"} {
    set pc [pll_clock $id $port]
    if {[llength $pc]} {
      lassign $pc per off duty unit
    }
    set ri [trace [sel c:[esc $id] {%ci:+[CLKIN1]} w:* %i]]
    if {[lindex $ri 1] eq "PORT"} { set pllin [lindex $ri 2] }
  }
  set root "$kind:$id"
  if {$kind eq "PLL"} { set root "PLL:$id:$port" }
  # Unknown roots are never "the same clock": keep each one unique.
  if {$kind eq "OTHER"} { set root "OTHER:[lindex $al 0]:$id" }
  lappend dinfo [dict create name $disp names $names kind $kind id $id port $port root $root \
    per $per off $off duty $duty unit $unit pllin $pllin nff $nff]
  set per_s -
  if {$per ne ""} { set per_s [format %.4f $per] }
  emit CLOCK $disp [join $names " "] $root $per_s $nff
  incr i
}
set ndom [llength $dinfo]

# Relation of two domains: SAME (same root net, same timing), PLL (same PLL/MMCM),
# PLLIO (PLL input clock vs. one of its outputs: related, phase not known here) or ASYNC.
proc relation {a b} {
  set ka [dict get $a kind]; set kb [dict get $b kind]
  if {[dict get $a root] eq [dict get $b root]} { return SAME }
  if {$ka eq "PLL" && $kb eq "PLL" && [dict get $a id] eq [dict get $b id]} { return PLL }
  if {$ka eq "PORT" && $kb eq "PLL" && [dict get $b pllin] eq [dict get $a id]} { return PLLIO }
  if {$kb eq "PORT" && $ka eq "PLL" && [dict get $a pllin] eq [dict get $b id]} { return PLLIO }
  return ASYNC
}
proc gcd {a b} { while {$b} { set t [expr {$a % $b}]; set a $b; set b $t }; return $a }
# Smallest positive launch->capture distance (setup requirement) over the common period.
proc requirement {a ea b eb} {
  set pa [dict get $a per]; set pb [dict get $b per]
  set ua [dict get $a unit]; set ub [dict get $b unit]
  if {$ua <= 0 || $ub <= 0} { return "" }
  set la [expr {[dict get $a off] + ($ea eq "neg" ? [dict get $a duty] * $pa : 0.0)}]
  set lb [expr {[dict get $b off] + ($eb eq "neg" ? [dict get $b duty] * $pb : 0.0)}]
  set n [expr {$ub / [gcd $ua $ub]}]
  if {$n > 1000} { set n 1000 }
  set eps 1e-6
  set best ""
  for {set k 0} {$k < $n} {incr k} {
    set t [expr {$la + $k * $pa}]
    set j [expr {floor(($t - $lb) / $pb) + 1}]
    set c [expr {$lb + $j * $pb}]
    while {$c - $t <= $eps} { set c [expr {$c + $pb}] }
    while {$c - $pb - $t > $eps} { set c [expr {$c - $pb}] }
    set d [expr {$c - $t}]
    if {$best eq "" || $d < $best} { set best $d }
  }
  return $best
}
set rel [dict create]
for {set a 0} {$a < $ndom} {incr a} {
  for {set b 0} {$b < $ndom} {incr b} {
    if {$a == $b} continue
    set A [lindex $dinfo $a]; set B [lindex $dinfo $b]
    set r [relation $A $B]
    dict set rel $a,$b $r
    if {($r eq "SAME" || $r eq "PLL") && [dict get $A per] ne "" && [dict get $B per] ne ""} {
      foreach ea {pos neg} {
        foreach eb {pos neg} {
          set q [requirement $A $ea $B $eb]
          if {$q ne ""} { emit REQ [dict get $A name] [dict get $B name] $ea $eb [format %.4f $q] }
        }
      }
    }
  }
}

# --- crossings ---------------------------------------------------------------------------
# Readable FF name: public Q net name (or the cell name) + source location.
proc ffname {c} {
  set n $c
  foreach q [sel c:[esc $c] {%co:+[Q]} w:* %i %a] {
    if {![string match {$*} $q]} { set n $q; break }
  }
  if {![catch {rtlil::get_attr -string $::top $c src} s] && $s ne ""} {
    set s [lindex [split $s |] 0]
    regsub {^.*[/\\]} $s "" s
    regsub {\.[0-9]+-[0-9]+\.[0-9]+$} $s "" s
    append n " ($s)"
  }
  return $n
}
# ASYNC_REG on the FF cell or on the register (bus) its Q drives.
proc has_async_reg {c} {
  if {[lsearch -exact $::async_names $c] >= 0} { return 1 }
  foreach q [sel c:[esc $c] {%co:+[Q]} w:* %i %a] {
    regsub {\[[0-9]+\]$} $q "" base
    if {[lsearch -exact $::async_names $base] >= 0} { return 1 }
  }
  return 0
}
set maxdest 200
for {set j 0} {$j < $ndom} {incr j} {
  yosys select -set cone @d$j "%ci:+\[[join $ffin ,]\]" $rule_b
  for {set i 0} {$i < $ndom} {incr i} {
    if {$i == $j} continue
    yosys select -set sx @cone @d$i %i
    set sxl [sel @sx]
    if {[llength $sxl] == 0} continue
    set X [dict get [lindex $dinfo $i] name]
    set Y [dict get [lindex $dinfo $j] name]
    set r [dict get $rel $i,$j]
    yosys select -set fw @sx {%co:+[Q]} $rule_f
    set dests [sel @fw @d$j %i]
    if {$r eq "SAME" || $r eq "PLL" || $r eq "PLLIO"} {
      set kind [expr {$r eq "PLLIO" ? "PLLIO" : "RELATED"}]
      emit CROSS $kind $X $Y "[llength $dests] FF(s)" "[llength $sxl] FF(s)" ""
      continue
    }
    set nsync 0
    set ncross 0
    foreach d $dests {
      if {[incr ncross] > $maxdest} {
        emit NOTE "$X -> $Y: more than $maxdest destination FFs, the rest is not listed"
        break
      }
      set dn [esc $d]
      set drv [sel c:$dn {%ci:+[D]} w:* %i %a {%ci:+[Q]} @ffs %i]
      set direct [expr {[llength $drv] == 1 && [lsearch -exact $sxl [lindex $drv 0]] >= 0}]
      set ctrl [sel c:$dn "%ci:+\[CE,R,S,CLR,PRE\]" w:* %i $rule_b @sx %i]
      set srcs [sel c:$dn "%ci:+\[[join $ffin ,]\]" w:* %i $rule_b @sx %i]
      set readers [sel c:$dn {%co:+[Q]} w:* %i %a %co w:* %d]
      set next [sel c:$dn {%co:+[Q]} w:* %i %a {%co:+[D]} @d$j %i]
      set isport [llength [sel c:$dn {%co:+[Q]} w:* %i %a x:* %i]]
      set stage1 [expr {[llength $readers] == 1 && [llength $next] == 1
                        && [lindex $next 0] eq [lindex $readers 0] && [lindex $next 0] ne $d
                        && !$isport}]
      set src [expr {$direct ? [lindex $drv 0] : [lindex $srcs 0]}]
      set note ""
      if {[llength $ctrl]} {
        set kind UNSYNC
        set note "crosses into a control pin (CE/R/S/CLR/PRE)"
      } elseif {$direct && $stage1} {
        set kind SYNC
        incr nsync
        if {!([has_async_reg $d] && [has_async_reg [lindex $next 0]])} {
          set note "ASYNC_REG not set (info)"
        }
      } elseif {$stage1} {
        set kind LOGIC
        set note "combinational logic before the first synchronizer stage"
      } elseif {$direct} {
        set kind UNSYNC
        set note "single flop: its output is used directly (no second stage)"
      } else {
        set kind UNSYNC
        set note "logic straight into the destination domain"
      }
      emit CROSS $kind $X $Y [ffname $d] [ffname $src] $note
    }
    if {$nsync > 1} { emit MULTI $X $Y $nsync }
  }
}

set fh [open $outf w]
foreach l $lines { puts $fh $l }
close $fh
