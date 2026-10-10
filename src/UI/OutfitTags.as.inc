   // Appended prototype methods; all original renderer actions stay unchanged.
   function qoInstallWatcher()
   {
      var watcher = this.createEmptyMovieClip("qoTagWatcher",this.getNextHighestDepth());
      watcher.onEnterFrame = function()
      {
         if(getTimer() - this.qoLastTick >= 150 || this.qoLastTick == undefined)
         {
            this.qoLastTick = getTimer();
            this._parent.qoRefreshOutfitName(false);
         }
      };
   }
   function qoReadTagIndex()
   {
      var now = getTimer();
      if(_root.qoTagIndex == undefined || now - _root.qoTagReadAt >= 150)
      {
         _root.qoTagReadAt = now;
         var values = _root.m_FG_OutfitTags;
         var signature = values == undefined ? "" : values.join("|");
         if(_root.qoTagIndex == undefined || signature != _root.qoTagSignature)
         {
            var index = {};
            // Recognize pairs rather than assuming a zero/one-based binding.
            for(var i = 0; values != undefined && i + 1 < values.length; i++)
            {
               var id = String(values[i]).toLowerCase();
               var tag = String(values[i + 1]);
               if(id.length == 17 && id.charAt(0) == "w" && tag.charAt(0) == "[")
               {
                  index[id] = tag;
                  i++;
               }
            }
            _root.qoTagIndex = index;
            _root.qoTagSignature = signature;
         }
      }
      return _root.qoTagIndex;
   }
   function qoTagsForRow()
   {
      var mode = _root.m_InventoryMode;
      var tab = _root.m_SelectedTab;
      if(this.qoApplyRenderer)
      {
         // ApplyDialog supplies real itemId/slots but may also be opened from a horse list.
         var application = _root.m_Application;
         if(application == undefined || application.GetInventoryId() != _root.m_PlayerInventoryIdx)
         {
            return "";
         }
      }
      // Native repair mode uses the player's inventory tab, including selected rows.
      else if(!(mode == 0 && tab == 0 || mode == 11 && tab == 0 || mode == 6 && (tab == 1 || tab == 2 && this.data.type == 3)))
      {
         return "";
      }
      var index = this.qoReadTagIndex();
      var ids = this.data.slots;
      if(ids == undefined || ids.length == 0)
      {
         ids = [this.data.itemId];
      }
      var combined = "";
      for(var i = 0; i < ids.length; i++)
      {
         var tag = index[String(ids[i]).toLowerCase()];
         if(tag != undefined)
         {
            combined += tag;
         }
      }
      var result = "";
      for(var slot = 1; slot <= 10; slot++)
      {
         var label = "[" + slot + "]";
         if(combined.indexOf(label) >= 0)
         {
            result += label;
         }
      }
      return result;
   }
   function qoApplyOutfitLabel(tags)
   {
      var nameField = this.tfName;
      var tagField = this.qoNameTag;
      if(!nameField) { return; }
      if(this.qoNameField != nameField)
      {
         this.qoNameField = nameField;
         this.qoNameWidth = nameField._width;
      }
      nameField._width = this.qoNameWidth;
      if(tags == "")
      {
         if(tagField != undefined) { tagField.text = ""; tagField._visible = false; }
         return;
      }
      if(tagField == undefined)
      {
         this.createTextField("qoNameTag",this.getNextHighestDepth(),0,0,100,30);
         tagField = this.qoNameTag;
      }
      if(tagField == undefined)
      {
         _root.qoHookState = "QO5 label-create-failed";
         return;
      }
      // The original field keeps its localization key. A separate field
      // avoids appending raw labels to a string translated by native GFx.
      tagField.noTranslate = true;
      tagField.embedFonts = nameField.embedFonts;
      tagField.selectable = false;
      tagField.multiline = false;
      tagField.wordWrap = false;
      tagField.html = false;
      var format = nameField.getTextFormat();
      format.align = "left";
      tagField.setNewTextFormat(format);
      tagField.text = tags;
      tagField.setTextFormat(format);
      tagField.textColor = nameField.textColor;
      var width = Math.min(tagField.textWidth + 6,this.qoNameWidth - 4);
      var offset = Math.min(nameField.textWidth + 6,this.qoNameWidth - width);
      nameField._width = Math.max(4,offset - 2);
      tagField._x = nameField._x + offset;
      tagField._y = nameField._y;
      tagField._width = width;
      tagField._height = nameField._height;
      tagField._visible = true;
      _root.qoHookState = "QO5 label-painted; tags=" + tags;
   }
   function qoRefreshOutfitName(force)
   {
      if(!this.data || this.data.heading || !this.tfName)
      {
         this.qoApplyOutfitLabel("");
         return;
      }
      this.qoApplyOutfitLabel(this.qoTagsForRow());
   }
