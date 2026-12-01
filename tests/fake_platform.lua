-- in-memory computer: files are a table, downloads come from a table of urls
local fake = {}

function fake.new(urls)
  local p = { files = {}, urls = urls or {}, lines = {}, errors = {}, answers = {}, downloads = 0 }

  function p.read(path) return p.files[path] end
  function p.write(path, data) p.files[path] = data end
  function p.delete(path) p.files[path] = nil end
  function p.get(url)
    p.downloads = p.downloads + 1
    local body = p.urls[url]
    if body == nil then return nil, "HTTP 404" end
    return body
  end
  function p.out(text) p.lines[#p.lines + 1] = text end
  function p.err(text) p.errors[#p.errors + 1] = text end
  function p.read_line() return table.remove(p.answers, 1) end
  function p.output() return table.concat(p.lines, "\n") end
  function p.error_output() return table.concat(p.errors, "\n") end

  return p
end

return fake
