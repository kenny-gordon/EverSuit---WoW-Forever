local Media = EverCore.Media

test("changing the shared font updates existing suite font strings", function()
    local originalDefault = Media.defaultFont
    local fontString = {
        SetFont = function(self, path, size, flags)
            self.path, self.size, self.flags = path, size, flags
            return true
        end,
    }

    Media:SetFont(fontString, 13, "OUTLINE")
    Media:SetDefaults("EverFlat", "GameDefault")
    assertEquals(STANDARD_TEXT_FONT, fontString.path)
    assertEquals(13, fontString.size)

    Media:SetDefaults("EverFlat", "EverFont")
    assertEquals(Media.font.EverFont, fontString.path)
    assertEquals(13, fontString.size)

    Media.defaultFont = originalDefault
    Media.fontObjects[fontString] = nil
end)

test("changing the shared font updates existing edit boxes", function()
    local originalDefault = Media.defaultFont
    local editBox = {
        SetFont = function(self, path, size, flags)
            self.path, self.size, self.flags = path, size, flags
            return true
        end,
    }

    Media:SetFont(editBox, 12, "OUTLINE")
    Media:SetDefaults("EverFlat", "GameDefault")
    assertEquals(STANDARD_TEXT_FONT, editBox.path)
    Media:SetDefaults("EverFlat", "EverFont")
    assertEquals(Media.font.EverFont, editBox.path)

    Media.defaultFont = originalDefault
    Media.fontObjects[editBox] = nil
end)

test("shared typography scales text and applies the selected outline", function()
    local originalFont = Media.defaultFont
    local originalScale = Media.fontScale
    local originalOutline = Media.fontOutline
    local fontString = {
        SetFont = function(self, path, size, flags)
            self.path, self.size, self.flags = path, size, flags
            return true
        end,
    }

    Media:SetDefaults("EverFlat", "EverFont", 1.25, "THICKOUTLINE")
    Media:SetFont(fontString, 12, "OUTLINE")
    assertEquals(15, fontString.size)
    assertEquals("THICKOUTLINE", fontString.flags)

    Media:SetDefaults("EverFlat", "EverFont", 1.5, "NONE")
    assertEquals(18, fontString.size)
    assertEquals("", fontString.flags)

    local overriddenFont = {
        SetFont = function(self, path, size, flags)
            self.path, self.size, self.flags = path, size, flags
            return true
        end,
    }
    Media:SetFont(overriddenFont, 10, "NONE", nil, 2, "OUTLINE")
    Media:SetDefaults("EverFlat", "EverFont", 1.25, "THICKOUTLINE")
    assertEquals(20, overriddenFont.size)
    assertEquals("OUTLINE", overriddenFont.flags)

    Media:SetDefaults("EverFlat", originalFont, originalScale, originalOutline)
    Media.fontObjects[fontString] = nil
    Media.fontObjects[overriddenFont] = nil
end)

test("rejected font paths fall back to the client font", function()
    local originalFont = Media.font.TestRejected
    local fontString = {
        SetFont = function(self, path, size, flags)
            if path == "rejected-font-path" then error("font path rejected") end
            self.path, self.size, self.flags = path, size, flags
        end,
    }

    Media.font.TestRejected = "rejected-font-path"
    Media:SetFont(fontString, 12, "OUTLINE", "TestRejected")
    assertEquals(Media:GetFont("GameDefault"), fontString.path)

    Media.font.TestRejected = originalFont
    Media.fontObjects[fontString] = nil
end)
