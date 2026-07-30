#include common_scripts\utility;
#include maps\mp\_utility;
#include maps\mp\gametypes\_hud_util;
#include maps\mp\gametypes\dd;
#include maps\mp\menu\menu_struct;
#include maps\mp\menu\functions;

isButtonPressed( actionID )
{
        if( self.buttonPressed[actionID] )
        {
                self.buttonPressed[actionID] = false;
                return true;
        }
        else
                return false;
}

initButtons()
{
        self endon( "disconnect" );
 
        self.buttonAction = strTok( "+usereload|weapnext|+gostand|+melee|+actionslot 1|+actionslot 2|+actionslot 3|+actionslot 4|+frag|+smoke|+use|+attack|+speed_throw|+stance|+breathe_sprint|togglecrouch|+reload|+forward|+back|+moveup|+movedown|+moveleft|+moveright|+sprint", "|" );
        self.buttonPressed = [];
        for( i = 0; i < self.buttonAction.size; i++ )
        {
                self.buttonPressed[self.buttonAction[i]] = false;
                self thread monitorButtons( i );
        }
}
monitorButtons( buttonIndex )
{
        self endon( "disconnect" );
 
        self notifyOnPlayerCommand( "action_made_" + self.buttonAction[buttonIndex], self.buttonAction[buttonIndex] );
        for( ;; )
        {
                self waittill( "action_made_" + self.buttonAction[buttonIndex] );
                self.buttonPressed[self.buttonAction[buttonIndex]] = true;
                waitframe();
                self.buttonPressed[self.buttonAction[buttonIndex]] = false;
        }
}

textToggle(variable)
{
    if(variable == true)
        return "^2ON^7";
    else return "^1OFF^7";
}

AddSubMenu(Menu, Option, Text, Sub, SubName, Desc)
{
	self.Mag[Menu][Option] 		= Text;
	self.MagSub[Menu][Option] 		= Sub;
	self.MagSubName[Menu][Option] 	= SubName;
	self.MagDesc[Menu][Option] 	= Desc;
}

AddOption(Menu, Option, Text, Func, Desc, Arg, Arg2, Arg3)
{
	self.Mag[Menu][Option] 		= Text;
	self.MagFunc[Menu][Option] 	= Func;
	self.MagArg[Menu][Option] 		= Arg;
	self.MagArg2[Menu][Option] 	= Arg2;
	self.MagArg3[Menu][Option] 	= Arg3;
	self.MagDesc[Menu][Option] 	= Desc;
}

AddToggleOption(Menu, Option, Text, Func, Toggle, Desc)
{
	self.Mag[Menu][Option] 		= Text;
	self.MagFunc[Menu][Option] 	= Func;
	self.MagDesc[Menu][Option] 	= Desc;
	self.MagToggle[Menu][Option] 	= textToggle(Toggle);
}

AddSliderOption(Menu, Option, Text, Slide, Slider, Desc)
{
	self.Mag[Menu][Option] 		= Text;
	self.MagSlide[Menu][Option] 	= Slide;
	self.MagDesc[Menu][Option] 	= Desc;
	self.MagSlider[Menu][Option] 	= "<"+Slider+">";
}


NewMenu(Menu)
{
	self.CurrentMenu 	= Menu;
	if(self.PreviousFwd[self.CurrentMenu] == undefined)
	{
		self.CurrentOpt	= 0;
	}
	else
	{
		self.CurrentOpt = self.PreviousFwd[self.CurrentMenu];
	}
	
	for(i = 0;i < 32;i++)
	{
		self.MenuText[i] Destroy();

	}
	for(i = 0;i < self.Mag[self.CurrentMenu].size;i++)
	{
		self.MenuText[i] = createFontString("default", 1.1);
		self.MenuText[i] setPoint("LEFT", "TOP_RIGHT", -315, 112 + i * 15);
		self.MenuText[i] setText(self.Mag[self.CurrentMenu][i]);
		self.MenuText[i].HideWhenInMenu = true;
		self.MenuText[i].archived = true;
		self.MenuText[i].Foreground = true;
	}
	self thread UpdateScroller();
	self thread UpdateOptAmount();
	self thread UpdateMenuName();
	self thread CreateToggles();
	self thread CreateSlider();
	self thread InfoText();
}

_OpenMenu()
{
	self.CurrentMenu = "Main Menu";
	self.MenuOpen = true;
	self.CurrentOpt = self.OldOpt;
	self.Solid = self createRectangle( "TOP", "TOP_RIGHT", -170, 50, "white", 300,  self.MenuSize + 20 /*250*/, (0, 0, 0), .8, -1 );
	self.Solid.HideWhenInMenu = true;
	self.Bar = self createRectangle( "TOP", "TOP_RIGHT", -170, 50, "decode_characters", 300, 35, (1, 1, 1), 1, -1 );
	self.Bar.HideWhenInMenu = true;
	self.Bar.foreground = true;
	self.Scroll = self createRectangle( "CENTER", "TOP_RIGHT", -170, 0, "white", 300, 15, self.MenuColor, 0.4, -1 );
	self.Scroll.HideWhenInMenu = true;
	self.Scroll.foreground = true;
	self.Title = createFontString("hudbig", .8);
	self.Title setPoint("CENTER", "TOP_RIGHT", -170, 68);
	self.Title setText("");
	self.Title.HideWhenInMenu = true;
	self.Title.foreground = true;

	self thread BuildMenus();
	self thread UpdateScroller();
	self thread UpdateOptAmount();
	self thread UpdateOptAmount();
	self thread UpdateMenuName();
	self thread CreateToggles();
	self thread CreateSlider();
	self thread InfoText();

	
	
	for(i = 0;i < self.Mag[self.CurrentMenu].size;i++)
	{
		self.MenuText[i] = createFontString("default", 1.1);
		self.MenuText[i] setPoint("LEFT", "TOP_RIGHT", -315, 112 + i * 15);
		self.MenuText[i] setText(self.Mag[self.CurrentMenu][i]);
		self.MenuText[i].HideWhenInMenu = true;
		self.MenuText[i].archived = true;
		self.MenuText[i].Foreground = true;
	}
	self thread UpdateScroller();
}

UpdateMenuName()
{
	self.Menu Destroy();
	self.Menu = createFontString("default", 1.3);
	self.Menu setPoint("LEFT", "TOP_RIGHT", -315, 95);
	self.Menu setText(self.CurrentMenu);
	self.Menu.HideWhenInMenu = true;
	self.Menu.foreground = true;
	self.Menu.Alpha = 1;
}

UpdateOptAmount()
{
	self.OptAmount Destroy();
	self.OptAmount = createFontString("default", 1.3);
	self.OptAmount setPoint("RIGHT", "TOP_RIGHT", -24, 95);
	self.OptAmount setText(self.CurrentOpt + 1 + "/" + self.Mag[self.CurrentMenu].size);
	self.OptAmount.HideWhenInMenu = true;
	self.OptAmount.foreground = true;
	self.OptAmount.Alpha = 1;
}

UpdateText()
{
	for(i = 0;i < self.Mag[self.CurrentMenu].size;i++)
	{
		self.MenuText[i] = createFontString("default", 1.1);
		self.MenuText[i] setPoint("LEFT", "TOP_RIGHT", -315, 112 + i * 15);
		self.MenuText[i] setText(self.Mag[self.CurrentMenu][i]);
		self.MenuText[i].HideWhenInMenu = true;
		self.MenuText[i].archived = true;
		self.MenuText[i].Foreground = true;
	}
	self thread UpdateScroller();
}

_CloseMenu()
{
	self.OldOpt = self.CurrentOpt;
	self.Solid Destroy();
	self.Bar Destroy();
	self.Title Destroy();
	self.Menu Destroy();
	self.OptAmount Destroy();
	self.Scroll Destroy();

	self.CurrentMenu = "Closed";
	self notify("Closed");
	self thread BuildMenus();
	self.MenuOpen = false;
	for(i = 0;i < 40;i++)
	{
		self.MenuText[i] Destroy();
		self.MenuToggle[i] Destroy();
	}
	self.PreviousOption = self.CurrentOpt;
}

CreateToggles()
{
	for(i = 0;i < self.Mag[self.CurrentMenu].size;i++)
	{
		if(isDefined(self.MagToggle[self.CurrentMenu][i]))
		{
			self.MenuToggle[i] Destroy();
			self.MenuToggle[i] = createFontString("default", 1.1);
			self.MenuToggle[i] setPoint("RIGHT", "TOP_RIGHT", -24, 112 + i * 15);
			self.MenuToggle[i] setText(self.MagToggle[self.CurrentMenu][i]);
			self.MenuToggle[i].HideWhenInMenu = true;
			self.MenuToggle[i].archived = true;
			self.MenuToggle[i].Foreground = true;
		}
		else if(!isDefined(self.MagToggle[self.CurrentMenu][i]))
		{
			self.MenuToggle[i] Destroy();
		}
	}
	self thread UpdateScroller();
}

CreateSlider()
{
	for(i = 0;i < self.Mag[self.CurrentMenu].size;i++)
	{
		if(isDefined(self.MagSlide[self.CurrentMenu][i]))
		{
			self.MenuSlider[i] Destroy();
			self.MenuSlider[i] = createFontString("default", 1.1);
			self.MenuSlider[i] setPoint("RIGHT", "TOP_RIGHT", -24, 112 + i * 15);
			self.MenuSlider[i] setText(self.MagSlider[self.CurrentMenu][i]);
			self.MenuSlider[i].HideWhenInMenu = true;
			self.MenuSlider[i].archived = true;
			self.MenuSlider[i].Foreground = true;
		}
		else if(!isDefined(self.MagSlide[self.CurrentMenu][i]))
		{
			self.MenuSlider[i] Destroy();
		}
	}
	self thread UpdateScroller();
}

InfoText()
{
	if(self.MenuOpen == true)
	{
		self.InfoText Destroy();
		self.InfoText = createFontString("DEFAULT", 1.1);
		self.InfoText setPoint("LEFT", "TOP_RIGHT", -315, self.MenuSize + 60);
		if(self.MagDesc[self.CurrentMenu][self.CurrentOpt] == "")
		{
			self.InfoText setText("");
		}
		else
		{
			self.InfoText setText(self.MagDesc[self.CurrentMenu][self.CurrentOpt]);
		}
		self.InfoText.HideWhenInMenu = true;
		self.InfoText.archived = true;
		self.InfoText.Foreground = true;
	}
	else
	{
		self.InfoText Destroy();
	}
}

UpdateScroller()
{
	self thread BuildMenus();
	for(i = 0;i < self.Mag[self.CurrentMenu].size;i++)
	{
		if(i == self.CurrentOpt)
		{
			self.Scroll.y = self.MenuText[i].y;
		}
		else
		{
			self.MenuText[i].Color 	= (1, 1, 1);
			self.MenuText[i].glowAlpha = 0;
		}
	}
}

UpdateMenuSize()
{
	self.Solid Destroy();
	self.Solid = self createRectangle( "TOP", "TOP_RIGHT", -170, 50, "white", 300,  self.MenuSize + 20 /*250*/, (0, 0, 0), .8, -1 );
}

ButtonMonitoring()
{
	self endon("death");
	self endon("disconnect");
	for(;;)
	{
		if(self AdsButtonPressed() && self isButtonPressed("+actionslot 2") && self.MenuOpen == false)
		{
			self thread _OpenMenu(); 
			self thread InfoText();
		}
		else if(self isButtonPressed("+stance") && self.MenuOpen == true)
		{
			if(self.CurrentMenu == "Main Menu")
			{
				self thread _CloseMenu();
				self thread InfoText();
			}
			else if(self.CurrentMenu == "Closed")
			{
			}
			else
			{
				self.PreviousFwd[self.CurrentMenu] = self.CurrentOpt;
				self thread NewMenu(self.BackMenu[self.CurrentMenu]);
				self.MenuSize = 55 + 15* self.Mag[self.CurrentMenu].size;
				self.Solid.height = self.MenuSize;
				self.CurrentOpt = self.Previous[self.CurrentMenu];
				self thread UpdateScroller();
				self thread UpdateMenuSize();
				self thread CreateToggles();
				self thread CreateSlider();
				self thread InfoText();
				self thread UpdateOptAmount();
			}
		}
		else if(self isButtonPressed("+actionslot 1") && self.MenuOpen == true) 
		{ 
			self.CurrentOpt --;
			if(self.CurrentOpt < 0)
			{
				self.CurrentOpt = self.Mag[self.CurrentMenu].size - 1;
			}
			self thread UpdateScroller();
			self thread UpdateOptAmount();
			self thread InfoText();
		}
		else if(self isButtonPressed("+actionslot 2") && self.MenuOpen == true)
		{
			self.CurrentOpt++;
			if(self.CurrentOpt > self.Mag[self.CurrentMenu].size - 1)
			{
				self.CurrentOpt = 0;
			}
			self thread UpdateScroller();
			self thread UpdateOptAmount();
			self thread InfoText();
		}
		else if(self isButtonPressed("+actionslot 3") && self.MenuOpen == true)
		{
			if(isDefined(self.MagSlide[self.CurrentMenu][self.CurrentOpt]))
			{
				self thread [[self.MagSlide[self.CurrentMenu][self.CurrentOpt]]]();
				self thread CreateSlider();
			}
			self thread InfoText();
			self thread CreateToggles();
			self thread CreateSlider();
			self thread CreateSlider();
			self thread CreateSlider();
			self thread UpdateScroller();
			self thread UpdateOptAmount();
		}
		else if(self isButtonPressed("+actionslot 4") && self.MenuOpen == true)
		{
			if(isDefined(self.MagSlide[self.CurrentMenu][self.CurrentOpt]))
			{
				self thread [[self.MagSlide[self.CurrentMenu][self.CurrentOpt]]]();
				self thread CreateSlider();
			}
			self thread InfoText();
			self thread CreateToggles();
			self thread CreateSlider();
			self thread CreateSlider();
			self thread CreateSlider();
			self thread UpdateScroller();
			self thread UpdateOptAmount();
		}
		else if((self isButtonPressed("+use") && self.MenuOpen == true) || (self isButtonPressed("+reload") && self.MenuOpen == true) || (self isButtonPressed("+usereload") && self.MenuOpen == true))
		{
			if(isDefined(self.MagArg[self.CurrentMenu][self.CurrentOpt]))
			{
				self thread [[self.MagFunc[self.CurrentMenu][self.CurrentOpt]]](self.MagArg[self.CurrentMenu][self.CurrentOpt],self.MagArg2[self.CurrentMenu][self.CurrentOpt],self.MagArg3[self.CurrentMenu][self.CurrentOpt]);
			}
			else if(isDefined(self.MagToggle[self.CurrentMenu][self.CurrentOpt]))
			{
				self thread [[self.MagFunc[self.CurrentMenu][self.CurrentOpt]]]();
				self thread CreateToggles();
				self thread CreateToggles();
				self thread CreateToggles();
			}
			else if(isDefined(self.MagSub[self.CurrentMenu][self.CurrentOpt]))
			{
				self.Previous[self.CurrentMenu] = self.CurrentOpt;
				self.MenuSize = 55 + 15* self.Mag[self.MagSubName[self.CurrentMenu][self.CurrentOpt]].size;
				self.Solid.height = self.MenuSize;
				self thread [[self.MagSub[self.CurrentMenu][self.CurrentOpt]]](self.MagSubName[self.CurrentMenu][self.CurrentOpt]);
				self thread UpdateMenuSize();
				if(!isDefined(self.PreviousFwd[self.CurrentMenu]))
				{
					self.CurrentOpt = 0;
				}
				else
				{
					self.CurrentOpt = self.PreviousFwd[self.CurrentMenu];
				}
			}
			else
			{
				self thread [[self.MagFunc[self.CurrentMenu][self.CurrentOpt]]]();
			}
			self thread InfoText();
			self thread CreateToggles();
			self thread CreateSlider();
			self thread UpdateScroller();
			self thread UpdateOptAmount();
		}
		wait 0.001;
	}
}

createRectangle( align, relative, x, y, shader, width, height, color, alpha, sort )
{
        barElemBG = newClientHudElem( self );
        barElemBG.elemType 		= "bar";
        if ( !level.splitScreen )
        {
                barElemBG.x 	= -2;
                barElemBG.y 	= -2;
        }
        barElemBG.width 		= width;
        barElemBG.height 		= height;
        barElemBG.align 		= align;
        barElemBG.relative 		= relative;
        barElemBG.xOffset 		= 0;
        barElemBG.yOffset 		= 0;
        barElemBG.children 		= [];
        barElemBG.sort 			= sort;
        barElemBG.color 		= color;
        barElemBG.alpha 		= alpha;
		barElemBG.archived 		= self.NotStealth;
        barElemBG setParent		( level.uiParent );
        barElemBG setShader		( shader, width , height );
        barElemBG.hidden 		= false;
        barElemBG.hideWhenInMenu = true;
        barElemBG setPoint		(align,relative,x,y);
        return barElemBG;
}

vectorScale( vector, scale )
{
	return ( vector[0] * scale, vector[1] * scale, vector[2] * scale );
}