# Security Architecture

[日本語](security.ja.md)

## Threat Model

This project treats client requests as untrusted input.

The security architecture addresses:

- Invalid or malformed payloads
- Unexpected request arguments
- Unauthorized skill requests
- Excessive request frequency
- Client-side manipulation of game values
- Residual player state after disconnection

## Security Controls

| Component           | Responsibility                                       |
| ------------------- | ---------------------------------------------------- |
| RateLimiter         | Token bucket rate limiting                           |
| RequestValidator    | Input type, range and size validation                |
| RemoteRegistry      | RemoteEvent registration and name validation         |
| SecureRemoteHandler | Request validation and exception handling            |
| RemoteEventBinding  | Server-side player identity and lifecycle management |
| SkillService        | Server-authoritative skill execution and cooldowns   |

## Server Authority

Clients request actions; the server validates and executes them.

Health, skill effects and cooldowns are controlled by the server.
Clients cannot specify healing amounts.

## Verification

- 192 automated test cases passed.
- Skill network integration tests passed.
- Two-client gameplay validation completed.
- Malformed payloads, unexpected arguments and unknown skills
  were tested in Roblox Studio.

## Supply Chain Security

- Inspect third-party assets and plugins.
- Review external module dependencies.
- Avoid unnecessary HTTP and dynamic code execution permissions.
- Never commit credentials or API keys.
- Maintain traceable changes through Git.

## Limitations

These controls address application-level security.

They do not prevent vulnerabilities in the Roblox engine,
operating system, or other platform components, including
remote code execution (RCE).

Studio validation does not guarantee security under all
production network conditions or attack scenarios.

## References

- [Client-Server Boundary](https://create.roblox.com/docs/scripting/security/client-server-boundary)
- [Third-Party Asset Vulnerabilities](https://create.roblox.com/docs/scripting/security/third-party-vulnerabilities)
