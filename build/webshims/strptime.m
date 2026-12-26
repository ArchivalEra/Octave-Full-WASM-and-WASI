## strptime: align Emscripten/musl strptime() defaults with native glibc (Octave 11.3.0).
## SPDX-License-Identifier: AGPL-3.0-or-later
##
## Native glibc leaves struct tm fields untouched when their conversion specifier
## is absent from FMT (Octave's sys::strptime initializes tm_mday=0, tm_mon=-1,
## tm_year=INT_MIN -> 0, and only calls mktime when year/mon/mday were all filled).
## Emscripten's musl strptime fills tm_mday=1 and tm_year=70 even when %d / %Y
## are absent, triggering mktime() and breaking datevec("1998") / datevec("Aug","mmm").

function [tm, nchars] = strptime (str, fmt)

  [tm, nchars] = builtin ("strptime", str, fmt);
  if (nchars <= 0 || ! ischar (fmt))
    return;
  endif

  ## Collect conversion specifiers actually present in fmt (ignoring "%%").
  has_year = false;
  has_mon = false;
  has_mday = false;
  has_hour = false;
  has_min = false;
  has_sec = false;
  has_wday = false;
  has_yday = false;
  i = 1;
  nf = length (fmt);
  while (i <= nf)
    if (fmt(i) == "%" && i < nf)
      i++;
      ## Skip optional E/O modifiers
      if ((fmt(i) == "E" || fmt(i) == "O") && i < nf)
        i++;
      endif
      c = fmt(i);
      switch (c)
        case "%"
          ## literal percent
        case {"Y", "y", "C", "G", "g"}
          has_year = true;
        case {"m", "b", "B", "h"}
          has_mon = true;
        case {"d", "e"}
          has_mday = true;
        case {"H", "I", "k", "l"}
          has_hour = true;
        case "M"
          has_min = true;
        case "S"
          has_sec = true;
        case {"a", "A", "u", "w"}
          has_wday = true;
        case "j"
          has_yday = true;
        case {"D", "x", "F"}
          has_year = true; has_mon = true; has_mday = true;
        case {"T", "X"}
          has_hour = true; has_min = true; has_sec = true;
        case "R"
          has_hour = true; has_min = true;
        case "r"
          has_hour = true; has_min = true; has_sec = true;
        case "c"
          has_year = true; has_mon = true; has_mday = true;
          has_hour = true; has_min = true; has_sec = true;
          has_wday = true;
        case "s"
          has_year = true; has_mon = true; has_mday = true;
          has_hour = true; has_min = true; has_sec = true;
          has_wday = true; has_yday = true;
      endswitch
    endif
    i++;
  endwhile

  if (! has_year)
    tm.year = 0;
  endif
  if (! has_mon)
    tm.mon = 0;
  endif
  if (! has_mday)
    tm.mday = 0;
  endif
  if (! has_hour)
    tm.hour = 0;
  endif
  if (! has_min)
    tm.min = 0;
  endif
  if (! has_sec)
    tm.sec = 0;
  endif
  if (! (has_year && has_mon && has_mday))
    if (! has_wday)
      tm.wday = 0;
    endif
    if (! has_yday)
      tm.yday = 0;
    endif
    tm.isdst = 0;
    tm.gmtoff = 0;
    tm.zone = "";
  endif

endfunction
