extends SceneTree
const Vehicle = preload("res://garage/armour.gd")
func _initialize() -> void:
    run.call_deferred()
func run() -> void:
    var start := Time.get_ticks_usec()
    print("shader parameters ",Vehicle.Enamel.get_shader_uniform_list().size())
    for model in range(2):
        var car := Vehicle.new()
        root.add_child(car)
        car.setup(model,model,176+model,1)
        print("vehicle ",model," loaded at ",(Time.get_ticks_usec()-start)*.001,"ms, ",car._bank.size()," meshes")
        var turns := 0
        var end_error := 0.0
        for distance in [6.,16.,22.,66.,109.,320.,42.,12.,1.]:
            var pose := Transform3D(Basis.from_euler(Vector3(.219,-.772,.107)),Vector3(23.4,-1.2,7.36))
            var turn := turns*.61
            var lift := sin(turn)*.219
            var kick := absf(sin(turn*.53))
            var belts := Vector2(turns*.51,turns*.345)
            var springs := PackedFloat32Array()
            for j in range((5+model)*2):
                springs.append(.219*sin(j*1.431+turn))
            var scar := {"p":Vector3(.2,.57,-1.044),"n":Vector3.FORWARD,"through":true,"piece":1}
            var state := {"id":1,"pose":pose,"turn":turn,"lift":lift,"kick":kick,"speed":3.7,"belts":belts,"springs":springs,"faults":{"left":2.0} if turns>2 and turns<8 else {},"live":turns!=3,"blaze":2. if turns==2 else 0.,"scars":[scar] if turns>1 else []}
            car.sync(state,1./60.,distance)
            var expected := pose*(Vector3(0,1.72,-.30)+Basis(Vector3.UP,turn)*(Vector3(0,.57,-1.07)+Basis(Vector3.RIGHT,lift)*Vector3(0,0,-float([3.5,4.07][model])+kick*float([.31,.41][model]))))
            end_error = maxf(end_error,car.muzzle().distance_to(expected))
            for node in car._parts:
                if node.mesh==null or node.mesh.get_surface_count()!=1:
                    print("FAIL geometry")
                    quit(2)
                    return
            if car._lod<2:
                for side in range(2):
                    var chain: PackedVector2Array = car._gear._paths[side]
                    if chain.size()<10 or chain[0].distance_to(chain[-1])>.0001:
                        print("FAIL chain")
                        quit(3)
                        return
            turns+=1
        if end_error>.0001:
            print("FAIL muzzle: ",end_error)
            quit(4)
            return
        print("verified ",turns," poses, maximum muzzle error ",end_error)
        car.free()
    print("PASS FORGE")
    quit(0)

