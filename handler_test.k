# Tests of the handler: an instance requiring a login, rendered by the engine with the handler.
import engine
import runtime
import schema

_platform = lambda handlerSettings: {str:}, endpoints: bool -> schema.PlatformSettings {
    _s = schema.PlatformSettings {
        defaultNamespace = "apps"
        stage = "prod"
        persistence = { objects = "fast-rwo", database = "fast-rwo" }
        storageClass = "standard"
        commonLabels = {}
        commonAnnotations = {}
        revisionHistoryLimit = 3
        timezone = "Europe/Zurich"
        networking = {
            ingress.prod = { name = "gw", namespace = "gateway", section = "https", domain = "apps.example.com" }
            rangeHosts = "10.0.0.0/16"
            rangeServices = "10.96.0.0/12"
        }
        probes = {
            normal = { interval = 10, livenessInterval = 30, timeout = 2, failures = 3, startupFailures = 60, delay = 0 }
            fast = { interval = 5, livenessInterval = 10, failures = 2 }
            relaxed = { interval = 30, livenessInterval = 120 }
            slow = { interval = 60, livenessInterval = 300 }
        }
        sizingCPU = {
            economic = { request = "50m", limit = "500m" }
            normal = { request = "100m", limit = "1" }
            fast = { request = "250m", limit = "2" }
            power = { request = "1", limit = "4" }
        }
        sizingRAM = {
            tiny = { request = "64Mi", limit = "64Mi" }
            small = { request = "128Mi", limit = "128Mi" }
            medium = { request = "256Mi", limit = "256Mi" }
            large = { request = "512Mi", limit = "512Mi" }
            xlarge = { request = "1Gi", limit = "1Gi" }
        }
        secretProviders = { vault = { refreshInterval = "15m" } }
        email.server = { server = "smtp.example.com" }
        ldapServer = { server = "ldap.example.com" }
        databases = {}
        redis = { repository = "redis", tag = "7.2" }
        memcached = { repository = "memcached", tag = "1.6" }
        nettool = { repository = "nicolaka/netshoot", tag = "latest" }
        authentication = {
            issuer = "https://auth.example.com/application/o/{applicationId}/"
            scopes = ["openid", "profile"]
            if endpoints:
                endpoints = {
                    authorization = "https://auth.example.com/application/o/authorize/"
                    token = "https://auth.example.com/application/o/token/"
                    jwks = "https://auth.example.com/application/o/{applicationId}/jwks/"
                }
        }
        customResources.airlock = schema.CustomResourceHandler { handler = handler, settings = handlerSettings }
    }
    _s
}

_app = lambda -> schema.Application {
    _a = schema.Application {
        metadata = { name = "tube", owner = "team-a" }
        components.tube = schema.ComponentService { units.tube = schema.ServiceUnit {
            image = { repository = "ghcr.io/alexta69/metube", tag = "2026.12.11" }
            ports.http = { port = 8081 }
        } }
        services.login = schema.AuthenticationSettings { upfront = True }
    }
    _a.metadata.config = schema.InstanceConfig { requireLogin = True }
    _a
}

_find = lambda rs: [any], kind: str -> any {
    _m = [r for r in rs if r.kind == kind]
    assert len( _m ) == 1, "expected one ${kind}, got ${len( _m )}"
    _m[0]
}

test_login_resources = lambda {
    _rs = engine.renderResources( _app(), _platform( {}, True ) )
    _jwks = _find( _rs, "JWKS" )
    assert _jwks.apiVersion == "microgateway.airlock.com/v1alpha1"
    assert _jwks.metadata.name == "tube-login" and _jwks.metadata.namespace == "apps"
    assert _jwks.spec.provider.remote.uri == "https://auth.example.com/application/o/tube/jwks/"
    _op = _find( _rs, "OIDCProvider" ).spec.static
    assert _op.issuer == "https://auth.example.com/application/o/tube/"
    assert _op.endpoints.authorization.uri == "https://auth.example.com/application/o/authorize/"
    assert _op.endpoints.token.uri == "https://auth.example.com/application/o/token/"
    assert _op.tokenValidation.idToken.signatureVerification.jwksRef.name == "tube-login"
    _rp = _find( _rs, "OIDCRelyingParty" ).spec
    assert _rp.oidcProviderRef.name == "tube-login"
    assert _rp.clientID == "tube"
    assert _rp.scopes == ["openid", "profile"]
    assert _rp.credentials.clientSecret.secretRef.name == "tube-login"
    assert _rp.redirectURI == "https://%REQ(:authority)%/.kplan/callback"
    assert _rp.pathMapping.redirectPath.matcher.exact == "/.kplan/callback"
    assert _rp.pathMapping.logoutPath.matcher.exact == "/.kplan/logout"
    _acp = _find( _rs, "AccessControlPolicy" ).spec
    _route = _find( _rs, "HTTPRoute" )
    assert _acp.targetRefs == [{ group = "gateway.networking.k8s.io", kind = "HTTPRoute", name = _route.metadata.name }]
    assert _acp.policies == [{ authorization.authentication.oidc.oidcRelyingPartyRef.name = "tube-login" }]
    _es = _find( _rs, "ExternalSecret" )
    assert _es.spec.target.name == "tube-login"
    assert _es.spec.data == [{ secretKey = "client.secret", remoteRef.key = "/tube/clientSecret" }]
}

test_paths_from_settings = lambda {
    _rs = engine.renderResources( _app(), _platform( { callbackPath = "/auth/cb", logoutPath = "/auth/out" }, True ) )
    _rp = _find( _rs, "OIDCRelyingParty" ).spec
    assert _rp.redirectURI == "https://%REQ(:authority)%/auth/cb"
    assert _rp.pathMapping.logoutPath.matcher.exact == "/auth/out"
}

test_endpoints_are_required = lambda {
    _msg = runtime.catch( lambda { engine.renderResources( _app(), _platform( {}, False ) ) } )
    assert "the platform names no OpenID Connect endpoints" in _msg, _msg
}

test_public_without_require_login = lambda {
    _a = _app()
    _a.metadata.config = schema.InstanceConfig {}
    _rs = engine.renderResources( _a, _platform( {}, True ) )
    assert not [r for r in _rs if r.kind in ["JWKS", "OIDCProvider", "OIDCRelyingParty", "AccessControlPolicy", "ExternalSecret"]]
}
