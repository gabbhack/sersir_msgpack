## Unrelated client policy, visible at the point of instantiation.
import sersir

func consumesPresence*[D: Deserializer](reader: D): bool = false
