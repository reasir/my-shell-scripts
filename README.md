# My Shell Scripts

![logo](./media/icon.svg)

This is the collection of my shell scripts.

The code here is far from "state of the art" form,
but at least it's supposed to work.

The operation logic of the scripts might not be obvious to anyone but me,
but feel free to take some notes.

> [!CAUTION]
> At the moment, the project is in early alpha stage,
> because I'm in the process of transferring all my scripts
> here (to the centralized repository).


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
chmod ug+x ./src/my-shell-scripts.bash
./src/my-shell-scripts.bash install
```

This will copy the content of `./src` directory
into `~/.local/bash/my-shell-scripts`,
and create symlinks to the scripts in `~/.local/bin`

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
* Project directory `~/.local/bash/my-shell-scripts`  
  (itself included: `~/.local/bash/my-shell-scripts/src/my-shell-scripts.bash`)

Or, just delete files above manually.


### Update

Clone the repository and cd into it again:
```bash
git clone "https://github.com/reasir/my-shell-scripts"
cd my-shell-scripts
```

Run:
```bash
./src/my-shell-scripts.bash update
```

Don't run the `update` command on the installed script;  
it searches for source files at a hardcoded path on my computer.

---------------------------------------

> [!NOTE]
> **AI Disclosure:**  
> Some of the scripts here were written using LLMs.  
> The scripts with name pattern `my-ai-*` are almost 100% AI-generated.  
> Other scripts may be partially generated or influenced by AI.


## TODO

* "terminate if sourced for modules"
* refactor function names (`_` -> `-`)
* deal with `return` in the loader
* fix `my-shell-scripts.bash`