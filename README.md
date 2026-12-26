# home-residential-exit

A skill for letting a cloud agent operate domestic accounts through your
own home broadband residential IP: Tailscale private network + sing-box
exit proxy on a home Mac (bound to the physical interface, bypassing any
VPN TUN) + a local forwarder and self-hosted browser on the cloud VM.

See [SKILL.md](SKILL.md) for architecture, setup, verification and safety
boundaries. Scripts in `scripts/` are templates — set your own credentials,
never commit real ones.

MIT License.
