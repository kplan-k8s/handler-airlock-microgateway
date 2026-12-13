# Changelog

Decisions about the handler, with their reasons; newest first. Versions are those of
`kplan.yaml` and `kcl.mod`.

## 2026-12-13

- The Makefile keeps the schema dependency of `kcl.mod` in step with `kplan.yaml`, from the
  engine's `Makefile.module` (this handler's dependencies are paths, so nothing changes for it).

## 2026-12-12

- First version, 0.1.0, for Microgateway 5.2 in Gateway API mode: a login at the gateway for
  applications without one of their own (`GatewayAuthentication` of the engine). All resources per
  instance in its namespace, as Microgateway's references carry no namespace; session handling
  stays with the platform's Gateway. Callback and logout under `/.kplan/`, so that they do not
  collide with paths of the applications. The client secret comes through an ExternalSecret of
  its own, as Microgateway expects the key `client.secret`.
