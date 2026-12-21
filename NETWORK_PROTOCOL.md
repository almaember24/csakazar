# Network protocol

WebSocket at /ws. Client messages: join_queue, fire, ping, profile and leave. Server messages: match_found, player_joined, player_left, shot, pong, profile_saved and error. The current backend is a prototype. Competitive hit validation is disabled; shot events are not authoritative damage.