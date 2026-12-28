# RTLPlayground

Model for switches running
[RTLPlayground firmware](https://github.com/RTLPlayground/firmware).

## Configuration

The model uses the HTTP input. The firmware only supports plain HTTP, with only
a password, and no username. As a result, `input.http.scheme` does not apply,
and the password is sent unencrypted.

```yaml
input:
  default: http
models:
  rtlplayground:
    password: your-password
```

## What is backed up

Oxidized stores the startup configuration saved in flash, and seperately a list
of applied but not saved-to-flash commands. The firmware does not provide a
consolodated currently running configuraiton output.

Back to [Model-Notes](README.md)
