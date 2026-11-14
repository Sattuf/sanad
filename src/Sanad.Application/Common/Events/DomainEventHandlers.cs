using MediatR;
using Sanad.Domain.Common;

namespace Sanad.Application.Common.Events;

/// <summary>غلاف يحوّل حدث Domain (بلا اعتماد على MediatR) إلى إشعار داخلي يُنشَر من معالج Outbox.</summary>
public sealed record DomainEventNotification<TEvent>(TEvent Event) : INotification where TEvent : IDomainEvent;
