# My Shell Scripts

![logo](./media/icon.svg)

This is the collection of my shell scripts.

The code here is far from "state of the art" form,
but at least it's supposed to work.

The operation logic of the scripts might not be obvious to anyone but me,
but feel free to take some notes.

## Management

### Install

Make sure that `~/.local/bin` is in the `$PATH` environment variable.

Clone this repository and open it:
```bash
git clone "https://github.com/reasir/my-shell-scripts"
cd my-shell-scripts
```

Run installation script:
```bash
chmod ug+x ./src/my-shell-scripts-ctl.bash
./src/my-shell-scripts-ctl.bash install
```

This will copy the contents of `src/` into `~/.local/bin/my-shell-scripts`,
and create symlinks to the scripts in `~/.local/bin`.

Next, remove the project if no longer needed:
```bash
cd ..
rm -rf ./my-shell-scripts
```


### Uninstall

Just run:
```bash
my-shell-scripts uninstall
```

This will call installed script that deletes:
* Symlinks in `~/.local/bin`;
* Installation directory `~/.local/bin/my-shell-scripts`
  (including `~/.local/bin/my-shell-scripts/my-shell-scripts-ctl.bash`)

Or, just delete files above manually.


### Update

Clone the repository and cd into it again:
```bash
git clone "https://github.com/reasir/my-shell-scripts"
cd my-shell-scripts
```

Run:
```bash
./src/my-shell-scripts-ctl.bash update
```

The `update` command reinstalls from `~/Projects/my-shell-scripts/src/my-shell-scripts-ctl.bash`.
Keep your development checkout at that path, or adjust `_SUITE_PROJECT_DIR` in `src/modules/init.bash` before using `update`.

---------------------------------------

> [!NOTE]
> **AI Disclosure:**  
> Some of the scripts here were written using LLMs.  
> The scripts with name pattern `my-ai-*` are almost 100% AI-generated.  
> Other scripts may be partially generated or influenced by AI.


## TODO

* make `update` discover the current checkout instead of relying on `_SUITE_PROJECT_DIR`
* `_init-assume-yes` -> `_flow-assume-yes`