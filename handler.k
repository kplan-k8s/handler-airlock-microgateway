# KPlan handler for Airlock Microgateway: logs users in at the gateway, through the platform's
# OpenID Connect provider, before their requests reach an application without a login of its own
# (`AuthenticationSettings.upfront`, `InstanceConfig.requireLogin`).
#
# Per GatewayAuthentication it renders, in the instance's namespace and named "<instance>-<key>":
# JWKS, OIDCProvider, OIDCRelyingParty, AccessControlPolicy (attached to the instance's HTTPRoutes)
# and an ExternalSecret with the client secret under the key Airlock expects ("client.secret").
# The gateway's session handling (SessionHandling, RedisProvider, GatewayParameters) is set up
# once per Gateway by the platform operator.
import engine
import schema

_AIRLOCK = "microgateway.airlock.com/v1alpha1"

# Settings of the handler, set by the platform operator.
schema Settings:
    # path the identity provider redirects to after the login; register
    # "https://<host><callbackPath>" as redirect URI of each client
    callbackPath: str = "/.kplan/callback"
    # path that ends the gateway's session
    logoutPath: str = "/.kplan/logout"

    check:
        callbackPath.startswith( "/" ) and logoutPath.startswith( "/" ), "callbackPath and logoutPath start with '/'"
        callbackPath != logoutPath, "callbackPath and logoutPath differ"
        "%" not in callbackPath, "callbackPath must not contain '%'"

_render = lambda instance: engine.InstanceData, app: schema.Application, key: str, resource: schema.GatewayAuthentication, settings: {str:} -> [{str:}] {
    _cfg = Settings { **settings }
    assert resource.endpoints, \
        "GatewayAuthentication '${key}': the platform names no OpenID Connect endpoints (authentication.endpoints); " + \
        "Airlock Microgateway reads no discovery document"
    _name = engine.resourceName( instance, key )
    [
        {
            apiVersion = _AIRLOCK
            kind = "JWKS"
            spec.provider.remote.uri = resource.endpoints.jwks
        }
        {
            apiVersion = _AIRLOCK
            kind = "OIDCProvider"
            spec.static = {
                issuer = resource.issuer
                endpoints = {
                    authorization.uri = resource.endpoints.authorization
                    token.uri = resource.endpoints.token
                }
                tokenValidation.idToken.signatureVerification.jwksRef.name = _name
            }
        }
        {
            apiVersion = _AIRLOCK
            kind = "OIDCRelyingParty"
            spec = {
                oidcProviderRef.name = _name
                clientID = resource.clientId
                scopes = ["openid"] + resource.scopes
                credentials.clientSecret = {
                    method = "BasicAuth"
                    secretRef.name = _name
                }
                redirectURI = "https://%REQ(:authority)%${_cfg.callbackPath}"
                pathMapping = {
                    redirectPath.matcher.exact = _cfg.callbackPath
                    logoutPath.matcher.exact = _cfg.logoutPath
                }
            }
        }
        {
            apiVersion = _AIRLOCK
            kind = "AccessControlPolicy"
            spec = {
                targetRefs = [
                    { group = "gateway.networking.k8s.io", kind = "HTTPRoute", name = r }
                    for r in resource.routes
                ]
                policies = [
                    { authorization.authentication.oidc.oidcRelyingPartyRef.name = _name }
                ]
            }
        }
        engine.externalSecret( instance, _name, { "client.secret" = resource.clientSecret } )
    ]
}

_checkSettings = lambda settings: {str:} -> bool {
    _cfg = Settings { **settings }
    True
}

# Entry point: the functions of the handler (engine handler API 1).
handler = lambda -> {str:} {
    {
        getAPI = lambda -> int { 1 }
        kinds = lambda -> [str] { ["kplan.io/v1alpha1/GatewayAuthentication"] }
        render = _render
        checkSettings = _checkSettings
    }
}
