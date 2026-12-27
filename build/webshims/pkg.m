## Octave-Full-Wasm — 最薄原生 pkg 适配器（零影子 DB / 零市场目录 / 零静默回退）
## 只做两件事：
##   1) Emscripten 下 geteuid() 恒为 0，官方 pkg 默认走 global_install（不在 IDBFS 下），
##      因此对 install/uninstall/rebuild 默认补 -local（除非显式传 -global / -local）。
##   2) symbolic 在路径上时把 IPC 后端钉到 system（本构建无 popen2/fork，走 Pyodide shim）。
## SPDX-License-Identifier: AGPL-3.0-or-later

function varargout = pkg (varargin)

  if (nargin >= 1 && ischar (varargin{1}))
    act = tolower (varargin{1});
    if (strcmp (act, "install") || strcmp (act, "uninstall") || strcmp (act, "rebuild"))
      has_scope = false;
      for k = 2:nargin
        if (ischar (varargin{k}) && (strcmp (varargin{k}, "-local") || strcmp (varargin{k}, "-global")))
          has_scope = true;
          break;
        endif
      endfor
      if (! has_scope)
        varargin = [varargin(1), {"-local"}, varargin(2:end)];
      endif
    endif
  endif

  persistent real_pkg;
  if (isempty (real_pkg))
    wdir = fileparts (mfilename ("fullpath"));
    oldp = path ();
    oldc = pwd ();
    unwind_protect
      rmpath (wdir);
      rfile = which ("pkg");
      if (isempty (rfile))
        error ("pkg: upstream pkg.m not found on loadpath");
      endif
      cd (fileparts (rfile));
      real_pkg = str2func ("pkg");
    unwind_protect_cleanup
      cd (oldc);
      path (oldp);
    end_unwind_protect
  endif

  if (nargout > 0)
    [varargout{1:nargout}] = real_pkg (varargin{:});
  else
    real_pkg (varargin{:});
  endif

  if (exist ("sympref") == 2)
    sympref ("ipc", "system");
  endif

endfunction
