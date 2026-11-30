# Avoid env.txt

Currently on skills/autonomous-pdd we create a file env.txt with the mistral credentials, and use it in skills/autonomous-pdd/scripts/launch_container.py to pass it to `docker` in the  "--env-file" argument

That's risky because it leaves the file in a directory close to agents. Instead we want skills/autonomous-pdd/scripts/launch_container.py to:

* read the key from a file ~/.mistral_key created with 600 permissions
* set the env var `MISTRAL_API_KEY` to the read key, for the python script
* call `subprocess.run` for `docker` passing `--env MISTRAL_API_KEY`  as argument

something along hte lines of 

```py
key = pathlib.Path.home().joinpath(".mistral_key").read_text().strip()
os.environ["MISTRAL_API_KEY"] = key          # subprocess.run inherits it
subprocess.run(
    ["docker", "run", "--env", "MISTRAL_API_KEY", ...],
    check=True,
)
```

by using `--env MISTRAL_API_KEY` we do not need to pass the key value to the docker command, and only leave it in the environment of the python process that runs skills/autonomous-pdd/scripts/launch_container.py

Implement this change, updating any affect part of skills/autonomous-pdd/scripts/launch_container.py , like the readme

See .agents/summary/index.md for a summary of this codebase

Evaluate:

- Does this make sense?
