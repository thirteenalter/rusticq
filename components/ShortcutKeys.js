.pragma library

function mediaKeys() {
    return [
        {qt:Qt.Key_VolumeUp,key:"XF86AudioRaiseVolume",label:"Volume up"},
        {qt:Qt.Key_VolumeDown,key:"XF86AudioLowerVolume",label:"Volume down"},
        {qt:Qt.Key_VolumeMute,key:"XF86AudioMute",label:"Speaker mute"},
        {qt:Qt.Key_MicMute,key:"XF86AudioMicMute",label:"Microphone mute"},
        {qt:Qt.Key_MonBrightnessUp,key:"XF86MonBrightnessUp",label:"Screen brightness up"},
        {qt:Qt.Key_MonBrightnessDown,key:"XF86MonBrightnessDown",label:"Screen brightness down"},
        {qt:Qt.Key_KeyboardBrightnessUp,key:"XF86KbdBrightnessUp",label:"Keyboard backlight up"},
        {qt:Qt.Key_KeyboardBrightnessDown,key:"XF86KbdBrightnessDown",label:"Keyboard backlight down"},
        {qt:Qt.Key_KeyboardLightOnOff,key:"XF86KbdLightOnOff",label:"Keyboard light toggle"},
        {qt:Qt.Key_MediaPlay,key:"XF86AudioPlay",label:"Media play"},
        {qt:Qt.Key_MediaPause,key:"XF86AudioPause",label:"Media pause"},
        {qt:Qt.Key_MediaTogglePlayPause,key:"XF86AudioPlay",label:"Media play / pause"},
        {qt:Qt.Key_MediaNext,key:"XF86AudioNext",label:"Next track"},
        {qt:Qt.Key_MediaPrevious,key:"XF86AudioPrev",label:"Previous track"},
        {qt:Qt.Key_MediaStop,key:"XF86AudioStop",label:"Media stop"},
        {qt:Qt.Key_TouchpadToggle,key:"XF86TouchpadToggle",label:"Trackpad toggle"},
        {qt:Qt.Key_TouchpadOn,key:"XF86TouchpadOn",label:"Trackpad on"},
        {qt:Qt.Key_TouchpadOff,key:"XF86TouchpadOff",label:"Trackpad off"},
        {qt:Qt.Key_Sleep,key:"XF86Sleep",label:"Sleep"},
        {qt:Qt.Key_WLAN,key:"XF86WLAN",label:"Wi-Fi toggle"}
    ];
}

function isModifier(key) {
    return [Qt.Key_Shift,Qt.Key_Control,Qt.Key_Alt,Qt.Key_Meta,
            Qt.Key_Super_L,Qt.Key_Super_R,Qt.Key_AltGr].indexOf(key)>=0;
}

function modifiers(mask) {
    const result=[];
    if(mask & Qt.MetaModifier)result.push("SUPER");
    if(mask & Qt.ControlModifier)result.push("CTRL");
    if(mask & Qt.AltModifier)result.push("ALT");
    if(mask & Qt.ShiftModifier)result.push("SHIFT");
    return result;
}

function fromEvent(event) {
    if(isModifier(event.key))return null;
    let key="",label="";
    const media=mediaKeys().find(item=>item.qt!==undefined && item.qt===event.key);
    if(media){key=media.key;label=media.label;}
    else if(event.key>=Qt.Key_F1 && event.key<=Qt.Key_F35)key="F"+(event.key-Qt.Key_F1+1);
    else if(event.key>=Qt.Key_A && event.key<=Qt.Key_Z)key=String.fromCharCode(event.key);
    else if(event.key>=Qt.Key_0 && event.key<=Qt.Key_9)key=(event.modifiers & Qt.KeypadModifier?"KP_":"")+String.fromCharCode(event.key);
    else {
        const keys={};
        keys[Qt.Key_Space]="SPACE";keys[Qt.Key_Return]="RETURN";keys[Qt.Key_Enter]="KP_Enter";
        keys[Qt.Key_Escape]="ESCAPE";keys[Qt.Key_Tab]="TAB";keys[Qt.Key_Backtab]="TAB";
        keys[Qt.Key_Backspace]="BACKSPACE";keys[Qt.Key_Delete]="Delete";keys[Qt.Key_Insert]="Insert";
        keys[Qt.Key_Home]="Home";keys[Qt.Key_End]="End";keys[Qt.Key_PageUp]="Prior";keys[Qt.Key_PageDown]="Next";
        keys[Qt.Key_Left]="Left";keys[Qt.Key_Right]="Right";keys[Qt.Key_Up]="Up";keys[Qt.Key_Down]="Down";
        keys[Qt.Key_Print]="PRINT";keys[Qt.Key_Pause]="Pause";keys[Qt.Key_CapsLock]="Caps_Lock";
        keys[Qt.Key_NumLock]="Num_Lock";keys[Qt.Key_ScrollLock]="Scroll_Lock";
        keys[Qt.Key_Plus]="plus";keys[Qt.Key_Minus]="minus";keys[Qt.Key_Equal]="equal";
        keys[Qt.Key_Comma]="comma";keys[Qt.Key_Period]="period";keys[Qt.Key_Slash]="slash";
        keys[Qt.Key_Backslash]="backslash";keys[Qt.Key_Semicolon]="semicolon";keys[Qt.Key_Apostrophe]="apostrophe";
        keys[Qt.Key_BracketLeft]="bracketleft";keys[Qt.Key_BracketRight]="bracketright";keys[Qt.Key_QuoteLeft]="grave";
        key=keys[event.key] || "";
    }
    if(!key)return null;
    const mods=modifiers(event.modifiers);
    if(event.key===Qt.Key_Backtab && mods.indexOf("SHIFT")<0)mods.push("SHIFT");
    return {combo:mods.concat([key]).join(" + "),label:label || key};
}
