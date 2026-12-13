# KPlan handler: Airlock Microgateway

Logs users in at the gateway, with [Airlock Microgateway](https://docs.airlock.com/microgateway/latest/)
in Kubernetes Gateway API mode, before their requests reach an application without a login of
its own. Packages declare such applications with an upfront `AuthenticationSettings`; instances
that set `requireLogin = True` are protected, others stay public. The engine hands each protected
instance to this handler as a `GatewayAuthentication`.

Per protected instance, in its namespace and named `<instance>-<service>` (e.g. `metube-login`):

| Kind | Content |
|---|---|
| `JWKS` | the provider's signing keys (`authentication.endpoints.jwks`) |
| `OIDCProvider` | issuer, authorization and token endpoint |
| `OIDCRelyingParty` | client id, client secret, scopes, callback and logout path |
| `AccessControlPolicy` | attached to the instance's HTTPRoutes: an authenticated session is required |
| `ExternalSecret` | the client secret from the secret store, under the key `client.secret` |

Tested with Microgateway 5.2.

## Prerequisites

- Airlock Microgateway with a license that includes the auth module (OIDC and sessions).
- The platform's Gateway with session handling: a `RedisProvider` and a `SessionHandling` in the
  Gateway's namespace, enabled by `GatewayParameters` (`defaults.sessionHandlingRef`) that the
  Gateway references (`infrastructure.parametersRef`). See Airlock's
  [session handling](https://docs.airlock.com/microgateway/latest/configuration-guides/setup/session-handling/) guide.
- An OpenID Connect provider, e.g. Authentik or Keycloak.

## Installing it in a platform

In the platform's `kplan.yaml`:

```yaml
spec:
  handlers:
    airlock_microgateway: { type: oci, url: ghcr.io/kplan-k8s/handler-airlock-microgateway, version: 0.1.0 }
```

In the platform settings, the provider's endpoints (Airlock reads no discovery document) and the
handler:

```kcl
authentication = {
    issuer = "https://auth.example.com/application/o/{applicationId}/"
    scopes = ["openid", "profile"]
    endpoints = {
        authorization = "https://auth.example.com/application/o/authorize/"
        token = "https://auth.example.com/application/o/token/"
        jwks = "https://auth.example.com/application/o/{applicationId}/jwks/"
    }
}
customResources = handlers.customResources( {
    airlock_microgateway.settings = {}
} )
```

| Setting | Default | Meaning |
|---|---|---|
| `callbackPath` | `/.kplan/callback` | path the provider redirects to after the login |
| `logoutPath` | `/.kplan/logout` | path that ends the gateway's session |

## Per instance

In the identity provider, a client per protected instance:

- client id: the instance name, or `clientId` of the package's `AuthenticationSettings`;
- redirect URI: `https://<instance host><callbackPath>`, e.g. `https://metube.apps.example.com/.kplan/callback`.

The instance owner stores the client secret in the secret store as `clientSecret`
(`/<instance>/clientSecret`).

## Limits

- The policy covers the instance's HTTPRoutes as a whole, and they must also match the callback
  and logout paths: the engine's default route (prefix `/`) does.
- Any authenticated user gets in; rules on claims or groups are not supported yet.
- Logout ends the gateway's session, not the one at the provider.

## Development

`make check` lints and tests the handler against the released schema and engine that `kcl.mod`
names. The schema's version follows `kplan.yaml` (`make version` sets it); the engine's is chosen:
raise it when the handler is adapted to a newer engine. `make version` and `make release` set and tag
a new version; the tag starts the workflow that publishes it to
`ghcr.io/kplan-k8s/handler-airlock-microgateway`. `make build push CUSTOM_OCI=<registry>` publishes
it to a registry of your own.
