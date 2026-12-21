-- craftler_npc: OpenAI-compatible chat completions client over Luanti's http_api

local LLM = {}

---Create a new LLM client.
-- @param http_api result of core.request_http_api() (may be nil)
-- @param config table with url, model, api_key, timeout, max_tokens
function LLM.new(http_api, config)
	local inst = {
		http_api = http_api,
		config = config or {},
		in_flight = {}, -- npc_id -> true while a request is pending
	}

	function inst:chat(npc_id, messages, callback)
		if not self.http_api then
			callback(nil, "HTTP API unavailable (check secure.http_mods)")
			return
		end
		if self.in_flight[npc_id] then
			callback(nil, "NPC is still thinking...")
			return
		end

		local cfg = self.config
		local extra_headers = { "Content-Type: application/json" }
		if cfg.api_key and cfg.api_key ~= "" then
			extra_headers[#extra_headers + 1] = "Authorization: Bearer " .. cfg.api_key
		end

		local body = core.write_json({
			model = cfg.model,
			messages = messages,
			max_tokens = cfg.max_tokens or 180,
			temperature = 0.8,
			chat_template_kwargs = {enable_thinking = false},
		})

		self.in_flight[npc_id] = true
		local done = false
		local function finish(reply, err)
			if done then return end
			done = true
			self.in_flight[npc_id] = nil
			callback(reply, err)
		end

		local req = {
			url = cfg.url,
			timeout = cfg.timeout or 30,
			method = "POST",
			data = body,
			extra_headers = extra_headers,
		}

		self.http_api.fetch(req, function(res)
			if not res then
				finish(nil, "LLM request failed (no response)")
				return
			end
			if not res.succeeded or not res.completed or not res.code then
				finish(nil, ("LLM HTTP error (%s)"):format(tostring(res.code)))
				return
			end
			local ok, data = pcall(core.parse_json, res.data)
			if not ok or type(data) ~= "table" or not data.choices
					or not data.choices[1] then
				finish(nil, "LLM returned an unexpected response")
				return
			end
			local content = data.choices[1].message
					and data.choices[1].message.content
			if type(content) ~= "string" or content == "" then
				finish(nil, "LLM returned an empty reply")
				return
			end
			finish(content, nil)
		end)
	end

	return inst
end

---M51: Build the relationship context fragment for the NPC's LLM system
-- prompt from the shared combat memories recorded on the entity.
-- Returns nil when nothing has been shared yet, otherwise a table:
-- {shared_memories = "mem1; mem2; ...", bond = <number>}.
function LLM.build_relationship_context(npc_ent)
	if type(npc_ent) ~= "table" then return nil end
	local mems = npc_ent._shared_memories
	if type(mems) ~= "table" or #mems == 0 then return nil end
	return {
		shared_memories = table.concat(mems, "; "),
		bond = tonumber(npc_ent._bond) or 0,
	}
end

return LLM