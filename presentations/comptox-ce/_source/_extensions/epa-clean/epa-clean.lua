--- epa-clean.lua: _extensions/epa/epa.lua with the clean theme's slide
--- backgrounds. Only revealjs_backgrounds() differs from that file.
---
--- Lay out EPA grid components for each output format.
---
--- Runs after prism (pre-ast) has resolved format-prefixed attributes, and
--- after Quarto has resolved `.content-visible` / `.content-hidden`, so a
--- grid only counts the children that survive for this format.
---
--- Grid components: `.cards`, `.stats`, and `.columns`. Their optional `cols`
--- attribute sets how many columns the grid uses; write it per format with
--- prism, e.g. `revealjs:cols="4" pptx:cols="2"`.
---
--- * pptx: pandoc lays out at most two `.column` divs and silently drops the
---   rest, so grids are repacked into `cols` columns (1 or 2, default 2),
---   keeping every child in source order. `.columns` with two or fewer
---   children and no `cols` is left for pandoc.
---   Within a column, text is moved ahead of images and tables, because
---   pandoc drops column text that follows a picture. A slide whose body has
---   anything besides its two-column grid gets a warning.
--- * HTML formats (revealjs): `cols` becomes the CSS variable `--cols`, which
---   the stylesheet uses for the grid width.

local GRID_CLASSES = { cards = true, stats = true, columns = true }

local function grid_kind(el)
  for _, class in ipairs(el.classes) do
    if GRID_CLASSES[class] then
      return class
    end
  end
  return nil
end

--- Blocks of one grid child: a Div contributes its content, anything else itself.
local function child_blocks(block)
  if block.t == "Div" then
    return block.content
  end
  return { block }
end

local function column(children)
  local blocks = pandoc.Blocks({})
  for _, child in ipairs(children) do
    blocks:extend(child_blocks(child))
  end
  return pandoc.Div(blocks, pandoc.Attr("", { "column" }))
end

local function pptx_grid(el)
  local kind = grid_kind(el)
  if not kind then
    return nil
  end

  local requested = el.attributes["cols"]
  local cols = tonumber(requested) or 2
  if cols > 2 then
    quarto.log.warning(string.format(
      "[epa] pptx slides hold at most two columns; using 2 for cols=%s on .%s", requested, kind))
    cols = 2
  end
  cols = math.max(math.floor(cols), 1)

  local children = {}
  for _, block in ipairs(el.content) do
    table.insert(children, block)
  end
  if kind == "columns" and #children <= 2 and requested == nil then
    return nil
  end

  if cols == 1 or #children <= 1 then
    return column(children).content
  end

  local split = math.ceil(#children / 2)
  local left, right = {}, {}
  for i, child in ipairs(children) do
    table.insert(i <= split and left or right, child)
  end
  return pandoc.Div({ column(left), column(right) }, pandoc.Attr("", { "columns" }))
end

--- A block pandoc's pptx writer lays out as a picture rather than text.
local function is_visual(block)
  if block.t == "Figure" or block.t == "Table" then
    return true
  end
  if block.t == "Para" or block.t == "Plain" then
    local has_image = false
    for _, inline in ipairs(block.content) do
      if inline.t == "Image" then
        has_image = true
      elseif inline.t ~= "Space" and inline.t ~= "SoftBreak" and inline.t ~= "LineBreak" then
        return false
      end
    end
    return has_image
  end
  if block.t == "Div" and #block.content > 0 then
    for _, child in ipairs(block.content) do
      if not is_visual(child) then
        return false
      end
    end
    return true
  end
  return false
end

--- In a pptx column pandoc keeps text *before* an image or table (it goes in
--- the Comparison layout's caption box) but drops text *after* it. Move a
--- column's text ahead of its visuals, keeping each group in source order.
local function pptx_column_order(el)
  if not el.classes:includes("column") then
    return nil
  end
  local text, visuals, text_after_visual = pandoc.Blocks({}), pandoc.Blocks({}), false
  for _, block in ipairs(el.content) do
    if is_visual(block) then
      visuals:insert(block)
    else
      text:insert(block)
      text_after_visual = text_after_visual or #visuals > 0
    end
  end
  if not text_after_visual then
    return nil
  end
  text:extend(visuals)
  el.content = text
  return el
end

--- Pandoc's pptx writer gives a two-column slide no room for other body
--- content: text before or after `.columns` lands on an untitled extra slide.
--- Warn so the author can move it into a column or use `pptx:cols="1"`.
local function pptx_check_slides(doc)
  local slide_level = tonumber(PANDOC_WRITER_OPTIONS.slide_level) or 2
  local title, has_columns, other = nil, false, 0

  local function flush()
    if has_columns and other > 0 then
      quarto.log.warning(string.format(
        "[epa] pptx: slide '%s' has content outside its two-column grid; " ..
        "pandoc moves it to an untitled extra slide. Put it in a column or use pptx:cols=\"1\".",
        title or "(untitled)"))
    end
    title, has_columns, other = nil, false, 0
  end

  for _, block in ipairs(doc.blocks) do
    if block.t == "Header" and block.level <= slide_level then
      flush()
      title = pandoc.utils.stringify(block)
    elseif block.t == "HorizontalRule" then
      flush()
    elseif block.t == "Div" and block.classes:includes("columns") then
      has_columns = true
    elseif not (block.t == "Div" and (block.classes:includes("notes") or block.classes:includes("hidden"))) then
      -- `hidden` divs are Quarto internals that pandoc does not write.
      other = other + 1
    end
  end
  flush()
end

local CARD_CLASSES = { card = true, stat = true }

--- HTML grids: `cols` -> CSS variable `--cols`. Headings inside a card or
--- stat become `.card-title` divs; left as headings, pandoc would wrap the card
--- in its own <section>, which reveal.js treats as a nested slide.
local function html_grid(el)
  local changed = false
  local cols = el.attributes["cols"]
  if grid_kind(el) and cols ~= nil then
    el.attributes["cols"] = nil
    local style = el.attributes["style"]
    local prefix = (style and style ~= "") and (style:gsub(";?%s*$", "; ")) or ""
    el.attributes["style"] = prefix .. "--cols: " .. cols .. ";"
    changed = true
  end

  for _, class in ipairs(el.classes) do
    if CARD_CLASSES[class] then
      el.content = el.content:walk({
        Header = function(h)
          return pandoc.Div(pandoc.Plain(h.content),
            pandoc.Attr(h.identifier, { "card-title" },
              { role = "heading", ["aria-level"] = tostring(h.level) }))
        end,
      })
      changed = true
      break
    end
  end
  return changed and el or nil
end

--- Match slide backgrounds to the light and inverse theme styles.
local LIGHT, DARK = "#FFFFFF", "#00673E"

local function revealjs_backgrounds()
  local slide_level = tonumber(PANDOC_WRITER_OPTIONS.slide_level) or 2
  return {
    Header = function(h)
      if h.level > slide_level then
        return nil
      end
      local attrs = h.attributes
      if attrs["background-image"] or attrs["background-color"] or attrs["background-iframe"]
        or attrs["background-video"] then
        return nil
      end
      local is_dark = h.classes:includes("inverse") or h.level < slide_level
      attrs["background-color"] = is_dark and DARK or LIGHT
      return h
    end,
  }
end

-- Pandoc otherwise flattens the search tiers into a numbered list.
local function pptx_ladder(div)
  if not div.classes:includes("ladder") then return end
  local shapes = {}
  local colors = { "00583B", "00704B", "2C8058", "F3BC60", "AD462C" }
  local function bar(i, text, width, fill, ink, size)
    local label = pandoc.utils.stringify(text):gsub("&", "&amp;"):gsub("<", "&lt;")
    local background = fill and ('<a:solidFill><a:srgbClr val="' .. fill .. '"/></a:solidFill>') or '<a:noFill/>'
    shapes[i] = string.format([[
      <p:sp><p:nvSpPr><p:cNvPr id="%d" name="Search tier %d"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>
      <p:spPr><a:xfrm><a:off x="%d" y="%d"/><a:ext cx="%d" cy="780000"/></a:xfrm>
      <a:prstGeom prst="rect"><a:avLst/></a:prstGeom>%s<a:ln><a:noFill/></a:ln></p:spPr>
      <p:txBody><a:bodyPr anchor="ctr"/><a:lstStyle/><a:p><a:pPr algn="ctr"/>
      <a:r><a:rPr sz="%d" b="%d"><a:solidFill><a:srgbClr val="%s"/></a:solidFill></a:rPr>
      <a:t>%s</a:t></a:r></a:p></p:txBody></p:sp>]],
      10+i, i, (12192000-width)/2, 1100000+(i-1)*895000, width, background,
      size, fill and 1 or 0, ink, label)
  end
  for i, tier in ipairs(div.content[1].content) do
    bar(i, tier, 3500000+i*1350000, colors[i], i == 4 and "13241B" or "FFFFFF", 2500)
  end
  bar(6, div.content[2], 11500000, nil, "13241B", 2200)
  return pandoc.RawBlock("openxml", table.concat(shapes))
end

-- Reuse Pandoc's editable table and the reference slide's geometry. The
-- PowerPoint writer ignores the CSS classes that color the HTML cells.
local function pptx_heatmap(div)
  -- Place the key below the editable matrix in the widescreen master.
  if div.classes:includes("heatmap-key") then
    local paragraphs = {}
    for i, block in ipairs(div.content) do
      local value = pandoc.utils.stringify(block):gsub("&", "&amp;"):gsub("<", "&lt;")
      -- The legend is a text box, so it does not inherit body paragraph spacing.
      local gap = i > 1 and '<a:pPr><a:spcBef><a:spcPts val="1000"/></a:spcBef></a:pPr>' or ''
      table.insert(paragraphs, '<a:p>' .. gap .. '<a:r><a:rPr sz="1900"/><a:t>' .. value .. '</a:t></a:r></a:p>')
    end
    return pandoc.RawBlock("openxml", [[<p:sp><p:nvSpPr><p:cNvPr id="25" name="Hazard legend"/>
      <p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="431800" y="5090000"/>
      <a:ext cx="11328400" cy="1640000"/></a:xfrm></p:spPr><p:txBody><a:bodyPr/><a:lstStyle/>]]
      .. table.concat(paragraphs) .. '</p:txBody></p:sp>')
  end
  local results = div.classes:includes("result-table")
  if not results and not div.classes:includes("heatmap") then return end
  -- Allocate space by endpoint label so longer headings fit on one line.
  local tbl = div.content[1]
  local specs = tbl.colspecs
  local widths = { Chemical = .13, Acute = .10, ["Skin / eye"] = .13,
    Sensitization = .21, Genotox = .13, ["Repeat-dose"] = .18, Cancer = .12 }
  for i, cell in ipairs(tbl.head.rows[1].cells) do
    specs[i][2] = results and ({ .44, .26, .30 })[i] or widths[pandoc.utils.stringify(cell.contents)]
  end
  tbl.colspecs = specs
  local fills = { VH = "842F20", H = "F6B098", M = "FAE6AE", L = "BDE4D6",
                  I = "DDE5EF", ["—"] = "F2F3F4" }
  local doc = pandoc.Pandoc(div.content)
  local archive = pandoc.zip.Archive(pandoc.write(doc, "pptx", PANDOC_WRITER_OPTIONS))
  for _, entry in ipairs(archive.entries) do
    if entry.path == "ppt/slides/slide1.xml" then
      local frame = assert(entry:contents():match("<p:graphicFrame>.-</p:graphicFrame>"))
      -- Leave the upper half for the API request and its short introduction.
      if results then
        local rows = #tbl.bodies[1].body + 1
        frame = frame:gsub('(<a:off x="%d+" y=")%d+', '%1' .. 4100000)
        frame = frame:gsub('(<a:ext cx="%d+" cy=")%d+', '%1' .. (rows * 650000))
      end
      -- Drop the Office accent style, including its blue header and banding.
      frame = frame:gsub("<a:tblPr.-</a:tblPr>", "<a:tblPr/>")
      local ink = '<a:solidFill><a:srgbClr val="000000"/></a:solidFill>'
      local paper = '<a:solidFill><a:srgbClr val="FFFFFF"/></a:solidFill>'
      local row = 0
      frame = frame:gsub('<a:tr .-</a:tr>', function(xml)
        row = row + 1
        local weight = row == 1 and 19050 or 6350
        local rule = '<a:lnB w="' .. weight .. '">' .. ink .. '</a:lnB>'
        xml = xml:gsub('<a:tr h="0">', results and '<a:tr h="650000">' or '<a:tr h="750000">')
        local col = 0
        return (xml:gsub("<a:tc>.-</a:tc>", function(cell)
          col = col + 1
          local label = row == 1 or col == 1
          local grade = cell:match("<a:t>(.-)</a:t>")
          local fill = not label and fills[grade]
          if results then
            fill = row == 1 and "00583B" or (row % 2 == 0 and "ECF5EF" or "FFFFFF")
          end
          local background = fill and ('<a:solidFill><a:srgbClr val="' .. fill .. '"/></a:solidFill>') or paper
          local props = '<a:tcPr anchor="ctr"><a:lnL><a:noFill/></a:lnL>' ..
            '<a:lnR><a:noFill/></a:lnR><a:lnT><a:noFill/></a:lnT>' ..
            rule .. background .. '</a:tcPr>'
          -- Preserve bold and italic source markings, with white text on dark red.
          cell = cell:gsub('<a:rPr(.-)/>', function(attrs)
            if label then attrs = ' b="1"' end
            local color = (grade == "VH" or (results and row == 1)) and paper or ink
            local size = results and 2400 or (row == 1 and 2000 or 2200)
            return '<a:rPr' .. attrs .. ' sz="' .. size .. '">' .. color .. '</a:rPr>'
          end)
          return (cell:gsub('<a:tcPr%s*/>', ''):gsub('</a:tc>', props .. '</a:tc>'))
        end))
      end)
      return pandoc.RawBlock("openxml", frame)
    end
  end
  error("Could not locate the heatmap in the PowerPoint slide")
end

if quarto.doc.is_format("pptx") then
  return { { Div = pptx_ladder }, { Div = pptx_heatmap }, { Div = pptx_grid }, { Div = pptx_column_order }, { Pandoc = pptx_check_slides } }
elseif quarto.doc.is_format("revealjs") then
  return { { Div = html_grid }, revealjs_backgrounds() }
elseif quarto.doc.is_format("html") then
  return { { Div = html_grid } }
end
return {}
