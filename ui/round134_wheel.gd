extends Control
const ExternalText = preload("res://domain/resources/external_content.gd")

var host
var task: Dictionary={}
var title: Label
var body: RichTextLabel
var details: RichTextLabel
var disk: TextureRect
var selected: TextureRect
var skip: Button
var reduced: CheckButton
var visuals: Dictionary
var shown_receipt=""
const RESULT_NAMES={"t2":"随机奖品","t3":"复制属性","t5":"转移属性","t6":"连续强化","t7":"随从变金","t8":"自动施法"}
const OUTCOMES={
	"t2":"按第%d档随机领取%d份奖品",
	"t3":"随机一名友军复制另一名友军的%s攻血，提供者不变",
	"t5":"移除店内随从，随机友军获%s攻血；无友军只补货",
	"t6":"友军或店内随从 +%d/+%d，抽到英雄或店主停止",
	"t7":"随机将最多%d个不同的普通店内随从变金",
	"t8":"尝试自动施放%d次随机酒馆法术，无可用法术时跳过"
}
func outcome_text(result: Dictionary) -> String:
	var scale=int(task.get("multiplier",1))
	var suffix=str(result.id).trim_prefix(host.game.R134.WHEEL)
	var factor="双倍" if scale==2 else ""
	var values={"t2":[int(task.locked_tier),2*scale],"t3":[factor],"t5":[factor],"t6":[10*scale,10*scale],"t7":[scale],"t8":[4*scale]}
	return OUTCOMES[suffix] % values[suffix]

func tex(key: String) -> Texture2D:
	return host.texture_for_path(host.registry.art_path_for_key(key))
func _ready() -> void:
	name="Round134Wheel";z_index=68;mouse_filter=Control.MOUSE_FILTER_IGNORE
	position=Vector2((host.size.x-850)*0.5,74);size=Vector2(850,650)
	visuals=JSON.parse_string(FileAccess.get_file_as_string("res://content/packs/round134_visuals.json"))
	for result in visuals.results:
		var d=host.registry.get_def(result.id)
		result.name=str(d.get("name",result.id));result.effect=str(d.get("text",""))
		if result.name==result.id:result.name=RESULT_NAMES[str(result.id).trim_prefix(host.game.R134.WHEEL)]
		result.custom=d.get("_external_text",false) and not d.get("_guide_text",false) and not result.effect.is_empty()
	var panel=Panel.new();panel.size=size;panel.mouse_filter=Control.MOUSE_FILTER_STOP;panel.add_theme_stylebox_override("panel",host.BTheme.style());add_child(panel)
	title=host.label(ExternalText.phrase("ui_round134_wheel._ready.e82086847d77", "奖励转盘"),24,Color("ffe09b"));title.position=Vector2(20,12);title.size=Vector2(810,34);add_child(title)
	disk=TextureRect.new();disk.texture=tex("ui:r134_wheel_disk:texture:normal:neutral");disk.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;disk.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;disk.position=Vector2(145,55);disk.size=Vector2(300,300);disk.pivot_offset=disk.size/2;disk.mouse_filter=Control.MOUSE_FILTER_IGNORE;add_child(disk)
	disk.position=Vector2(40,65)
	selected=TextureRect.new();selected.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;selected.size=disk.size;selected.mouse_filter=Control.MOUSE_FILTER_IGNORE;disk.add_child(selected)
	var hub=TextureRect.new();hub.texture=tex("ui:r134_wheel_hub:texture:normal:neutral");hub.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;hub.size=Vector2(62,62);hub.position=Vector2(119,119);hub.mouse_filter=Control.MOUSE_FILTER_IGNORE;disk.add_child(hub)
	var pointer=TextureRect.new();pointer.texture=tex("ui:r134_wheel_pointer:texture:normal:neutral");pointer.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;pointer.position=Vector2(271,41);pointer.size=Vector2(48,66);pointer.mouse_filter=Control.MOUSE_FILTER_IGNORE;add_child(pointer)
	pointer.position=Vector2(166,50)
	for i in visuals.results.size():
		var result=visuals.results[i]
		var icon=TextureRect.new();icon.texture=tex(result.asset_key);icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
		if icon.texture:
			icon.size=icon.texture.get_size();var factor=minf(55.0/icon.size.x,44.0/icon.size.y);icon.scale=Vector2.ONE*factor;icon.position=Vector2(365,58+i*51+(44-icon.size.y*factor)/2)
		add_child(icon)
		var legend=host.rich_label("",14,Color("e7dcb9"));legend.fit_content=false;legend.scroll_active=false;legend.bbcode_enabled=false;legend.position=Vector2(428,58+i*51);legend.size=Vector2(402,49);legend.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;legend.mouse_filter=Control.MOUSE_FILTER_PASS;add_child(legend)
		result.legend=legend
	body=host.rich_label("",20,Color("fff0c8"));body.fit_content=false;body.scroll_active=true;body.bbcode_enabled=false;body.position=Vector2(20,380);body.size=Vector2(810,82);body.mouse_filter=Control.MOUSE_FILTER_PASS;add_child(body)
	details=host.rich_label("",16,Color("d9d4eb"));details.fit_content=false;details.scroll_active=true;details.bbcode_enabled=false;details.position=Vector2(20,470);details.size=Vector2(810,100);details.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;details.mouse_filter=Control.MOUSE_FILTER_PASS;add_child(details)
	skip=host.button(ExternalText.phrase("ui_round134_wheel._ready.83b207df60fb", "跳过转盘动画"),func():if not task.is_empty():host.command("wheel_skip",{"receipt":task.receipt}),"WheelSkip");skip.position=Vector2(20,560);skip.size=Vector2(190,36);add_child(skip)
	var close=host.button(ExternalText.phrase("ui_round134_wheel._ready.47869f3c3571", "收起"),func():if not task.is_empty():task.read=true;visible=false,"WheelClose");close.position=Vector2(450,560);close.size=Vector2(120,36);add_child(close)
	close.position=Vector2(710,600);skip.position.y=600
	reduced=CheckButton.new();reduced.text=ExternalText.phrase("ui_round134_wheel._ready.6562592434ee", "减少动态");reduced.position=Vector2(185,560);reduced.size=Vector2(220,36);reduced.button_pressed=bool(host.game.state.get("r134_reduced_motion",false));reduced.toggled.connect(func(value):if not host.ui_blocked():host.set_reduced_motion(value));add_child(reduced)
	reduced.position.y=600
	reduced.position.x=225
	refresh_task()
func refresh_task() -> void:
	if host.game==null or not host.in_match:visible=false;return
	var p=host.game.state.players[0];task={}
	if not p.alive or not p.choices.is_empty():visible=false;return
	task=host.game.R134.presenting(p)
	if task.is_empty():
		for t in p.get("r134",{}).get("wheel",[]):
			if not t.get("read",false):task=t;break
	visible=not task.is_empty() and not task.get("read",false)
	if visible and task.receipt!=shown_receipt:
		shown_receipt=task.receipt
		for result in visuals.results:
			var legend=result.legend
			var summary=outcome_text(result)
			var heading=result.name+" · %d%%\n" % int(result.weight)
			legend.text=heading+summary
			legend.tooltip_text=legend.text+("\n"+result.effect if result.custom and result.effect!=summary else "")+"\n"+result.id
		details.scroll_to_line(0)
func _process(delta: float) -> void:
	refresh_task()
	reduced.set_pressed_no_signal(host.reduced_motion_enabled)
	if not visible:return
	var elapsed=float(task.ui_elapsed)
	var result=visuals.results.filter(func(v):return v.id==task.result_id)[0]
	var t=clampf(elapsed/4.0,0,1);var eased=1-pow(1-t,3)
	disk.rotation_degrees=(1440.0-90.0-float(result.center_deg))*eased
	selected.texture=tex("ui:r134_selected_"+str(result.id).trim_prefix(host.game.R134.WHEEL)+":texture:normal:neutral");selected.visible=elapsed>=4
	title.text=ExternalText.phrase("ui_round134_wheel._process.cb933cc59399", "奖励转盘 · ")+(ExternalText.phrase("ui_round134_wheel._process.70a2aa04960e", "转动中") if elapsed<4 else result.name)
	if int(task.get("multiplier",1))==2:title.text+=" · 效果 ×2"
	var description=ExternalText.phrase("round134_wheel.3a19b2c87e11", "本次从右侧六种结果中抽取一项。跳过动画不会改变结果。") if elapsed<4 else outcome_text(result)
	if elapsed>=4 and result.custom and result.effect!=description:description=result.effect+"\n本次："+description
	if body.text!=description:
		body.text=description
		body.scroll_to_line(0)
	var status=ExternalText.phrase("round134_wheel.c166a1bfe8c2", "连续强化的概率为 5%，其余各为 19%。") if elapsed<4.45 else feedback(result,elapsed)
	if details.text!=status:details.text=status
	skip.disabled=elapsed>=6.2
	if not skip.disabled:skip.text=ExternalText.phrase("ui_round134_wheel._process.83b207df60fb", "跳过动画")
	elif task.phase=="done":skip.text=ExternalText.phrase("ui_round134_wheel._process.a7a41f68a3d8", "结果已展开")
	elif host.game.state.paused:skip.text=ExternalText.phrase("ui_round134_wheel._process.2347146851d6", "已暂停，恢复后结算")
	else:skip.text=ExternalText.phrase("ui_round134_wheel._process.7e5b70c14a87", "结算中…")
	task.ui_phase="spin" if elapsed<4 else "selected" if elapsed<4.45 else "feedback"
func target_name(fact: Dictionary,index: int) -> String:
	var names=fact.get("target_names",[])
	if index<names.size() and not str(names[index]).is_empty():return str(names[index])
	var target=fact.targets[index]
	if target is Dictionary and target.has("to_id"):return str(host.registry.get_def(target.to_id).get("name",target.to_id))
	return "#%d" % int(target.to if target is Dictionary else target)

func feedback(result: Dictionary,elapsed: float) -> String:
	var lines=[];var shown=task.steps.size() if elapsed>=6.2 else mini(task.steps.size(),maxi(1,int((elapsed-4.45)/0.4)+1))
	for i in range(shown):
		var f=task.steps[i];var text=""
		if f.has("prize_id"):text=ExternalText.phrase("ui_round134_wheel.feedback.a7647824a68d", "抽到奖品：")+host.registry.get_def(f.prize_id).name
		elif f.has("stop"):text=ExternalText.phrase("ui_round134_wheel.feedback.bf61c604fd6c", "抽到")+(ExternalText.phrase("ui_round134_wheel.feedback.e2c1ca02fafe", "英雄") if f.stop=="hero" else ExternalText.phrase("ui_round134_wheel.feedback.13440ea33375", "店主"))+ExternalText.phrase("ui_round134_wheel.feedback.db1d475801e8", "，停止强化")
		elif f.has("cast"):
			var spells=[]
			for spell in f.get("spells",[]):spells.append(str(spell.name)+( " → "+str(spell.target.name) if spell.target.has("name") else ""))
			text="、".join(spells) if not spells.is_empty() else ExternalText.phrase("round134_wheel.6903311ccbf9", "本次没有可施放的法术")
		elif result.id.ends_with("t3") and f.targets.size()==2:
			text="%s 获得 +%d/+%d（来自 %s）" % [target_name(f,0),int(f.attack),int(f.health),target_name(f,1)]
		elif result.id.ends_with("t5") and not f.targets.is_empty():
			var transfers=[]
			for index in f.targets.size():
				var transfer=f.targets[index]
				var source=host.registry.get_def(str(transfer.get("from_id","")))
				var source_name=source.get("name","店内随从")
				var receiver=target_name(f,index)
				if not receiver.begins_with("#"):receiver+=" #%d" % int(transfer.to)
				transfers.append("%s #%d → %s +%d/+%d" % [source_name,int(transfer.from),receiver,int(transfer.attack),int(transfer.health)])
			text="\n".join(transfers)
		elif not f.targets.is_empty():
			var names=[]
			for index in f.targets.size():names.append(target_name(f,index))
			text="、".join(names)+(" +%d/+%d" % [int(f.attack),int(f.health)] if f.has("attack") else ExternalText.phrase("ui_round134_wheel.feedback.5c3059a331a1", " · 已变金"))
		else:text=ExternalText.phrase("ui_round134_wheel.feedback.fd3844aa0bd6", "没有转移攻血，酒馆已补货") if result.id.ends_with("t5") else ExternalText.phrase("ui_round134_wheel.feedback.bc458cd26158", "没有符合条件的目标")
		lines.append(ExternalText.phrase("ui_round134_wheel.feedback.c4ec0058ea7a", "第%d步 · %s") % [i+1,text])
	if task.get("blocked",false):lines.append("当前没有合适的奖品，等待补发。")
	elif task.phase!="done":lines.append(ExternalText.phrase("ui_round134_wheel.feedback.586644adfbad", "后续效果结算中…"))
	return "\n".join(lines)
static func build(table) -> void:
	var h=table.host;var p=h.game.state.players[0]
	for s in p.power_slots:
		if s.active_power_id==h.game.R134.POWER:
			var n=int(h.game.state.round);var rail=table.text(ExternalText.phrase("ui_round134_wheel.build.320eae254511", "下次第%d档 · 还有%d轮") % [h.game.R134.next_prize_tier(n),4-n%4],Rect2(table.power_areas.get(int(s.slot_id),table.area(table.Layout.power(0,1))).position+Vector2(0,82),Vector2(210,22)),14,Color("ffe19b"));rail.name="PrizeProgress"+str(s.slot_id);rail.z_index=28
	if not p.get("r134",{}).get("wheel",[]).is_empty():
		var history_button=table.action("转盘",table.rect(878,0,82,44),func():
			var history=p.r134.wheel
			var current=h.game.R134.presenting(p)
			if current.is_empty():current=history[-1]
			current.read=false
		,"WheelHistory")
		history_button.tooltip_text=ExternalText.phrase("ui_round134_wheel.build.b2ca34beaad2", "上次转盘结果")
