extends Node3D
## Jogo de mentira, do tamanho do exemplo de docs/GRAVAR.md: o dedo leva uma carta, solta, e ela voa até o slot.

signal pousou

const DEPTH := 6.0           ## a que distância da câmera a carta anda na mão
const FLIGHT := 0.39         ## segundos; não é um número inteiro de quadros, e a carta só chega ao slot no último deles


func pegar(p: Vector2) -> void:
	arrastar(p)


func arrastar(p: Vector2) -> void:
	$Carta.global_position = $Camera.project_position(p, DEPTH)


func soltar() -> void:
	var from: Transform3D = $Carta.global_transform
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void: $Carta.global_transform = from.interpolate_with($Slot.global_transform, t), 0.0, 1.0, FLIGHT)
	await tw.finished
	pousou.emit()
